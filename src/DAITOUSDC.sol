// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.18;

import {BaseHealthCheck, ERC20} from "@periphery/Bases/HealthCheck/BaseHealthCheck.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";
import {UniswapV3Swapper} from "@periphery/swappers/UniswapV3Swapper.sol";

import {IExchange, IPSM} from "./interfaces/IPSM.sol";
import {IStrategyInterface as IVault} from "./interfaces/IStrategyInterface.sol";

contract DAIToUSDC is BaseHealthCheck, UniswapV3Swapper {
    using SafeERC20 for ERC20;

    uint256 private constant WAD = 1e18;
    uint256 private constant SCALER = 1e12;

    address private constant USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address private constant PSM = 0xf6e72Db5454dd049d0788e411b06CfAF16853042; //LITE-PSM

    address public immutable VAULT;
    address public immutable DEPOSITOR;

    uint256 public swapSlippageBPS; //in BPS
    uint256 public maxAcceptableFeeOutPSM; //in WAD

    constructor(
        address _asset,
        string memory _name,
        address _vault,
        address _depositor
    ) BaseHealthCheck(_asset, _name) {
        VAULT = _vault;
        DEPOSITOR = _depositor;

        //use setMaxAcceptableFeeOutPSM(0) to force swap through Uniswap
        //0.05% expressed in WAD. If the PSM fee out is equal or bigger than this amount,
        //it is probably better to swap through the uniswap pool, accepting slippage.
        maxAcceptableFeeOutPSM = 5e14 + 1;
        swapSlippageBPS = 50; //0.5% expressed in BPS. Allow a slippage of 0.5% for swapping through uniswap.

        // Set uni swapper values
        base = _asset;
        _setUniFees(_asset, USDC, 100);

        //approvals:
        ERC20(_asset).forceApprove(PSM, type(uint).max); //approve the PSM
        ERC20(USDC).forceApprove(PSM, type(uint).max); //approve the PSM
        ERC20(USDC).forceApprove(VAULT, type(uint).max);
    }

    /*//////////////////////////////////////////////////////////////
                INTERNAL
    //////////////////////////////////////////////////////////////*/

    function availableDepositLimit(
        address _owner
    ) public view override returns (uint256) {
        //only allow deposits if PSM fee in and fee out are 0
        if (
            _owner == DEPOSITOR && IPSM(PSM).tin() == 0 && IPSM(PSM).tout() == 0
        ) {
            return IVault(VAULT).maxDeposit(address(this)) * SCALER;
        } else {
            return 0;
        }
    }

    function _deployFunds(uint256 _amount) internal override {
        //swap DAI --> USDC 1:1 through PSM (in USDC amount)
        IPSM(PSM).buyGem(address(this), _amount / SCALER);
        IVault(VAULT).deposit(_balanceOfUSDC(), address(this));
    }

    function availableWithdrawLimit(
        address /*_owner*/
    ) public view override returns (uint256) {
        return _balanceOfAsset() + _vaultsMaxWithdraw() * SCALER;
    }

    function _freeFunds(uint256 _amount) internal override {
        // Scale from DAI to USDC
        uint256 amountUSDC = _amount / SCALER;

        // Min of our balance or converting to shares rounding up
        amountUSDC = Math.min(
            _balanceOfVault(),
            IVault(VAULT).previewWithdraw(amountUSDC)
        );

        // Redeem shares, save actual amount withdrawn
        amountUSDC = IVault(VAULT).redeem(
            amountUSDC,
            address(this),
            address(this)
        ); //VAULT --> USDC

        uint256 feeOut = IPSM(PSM).tout(); //in WAD
        if (feeOut >= maxAcceptableFeeOutPSM) {
            //if PSM fee is greater than max
            //swap USDC --> DAI through Uniswap (in USDC amount)
            _swapFrom(
                USDC,
                address(asset),
                amountUSDC,
                ((_amount * (MAX_BPS - swapSlippageBPS)) / MAX_BPS) * SCALER
            );
        } else {
            //swap USDC --> DAI 1:1 through PSM (in USDC amount).
            IPSM(PSM).sellGem(address(this), amountUSDC);
        }
    }

    function _harvestAndReport()
        internal
        override
        returns (uint256 _totalAssets)
    {
        if (!TokenizedStrategy.isShutdown()) {
            uint256 currentBalance = _balanceOfAsset();
            if (
                currentBalance > WAD &&
                availableDepositLimit(DEPOSITOR) > currentBalance
            ) {
                _deployFunds(currentBalance);
            }
        }

        _totalAssets =
            _balanceOfAsset() +
            (_balanceOfUSDC() + _valueOfVault()) *
            SCALER;
    }

    function _balanceOfAsset() internal view returns (uint256) {
        return asset.balanceOf(address(this));
    }

    function _balanceOfUSDC() internal view returns (uint256) {
        return ERC20(USDC).balanceOf(address(this));
    }

    function _balanceOfVault() internal view returns (uint256) {
        return ERC20(VAULT).balanceOf(address(this));
    }

    function _valueOfVault() internal view returns (uint256) {
        return IVault(VAULT).convertToAssets(_balanceOfVault());
    }

    function _vaultsMaxWithdraw() internal view returns (uint256) {
        return
            IVault(VAULT).convertToAssets(
                IVault(VAULT).maxRedeem(address(this))
            );
    }

    // Set the maximum acceptable fee out of the PSM before we automatically switch to Uniswap swapping.
    // Set this to 0 to force swapping through uniswap
    function setMaxAcceptableFeeOutPSM(
        uint256 _maxAcceptableFeeOutPSM
    ) external onlyManagement {
        require(_maxAcceptableFeeOutPSM <= WAD);
        maxAcceptableFeeOutPSM = _maxAcceptableFeeOutPSM;
    }

    // Set the slippage for deposits in basis points.
    function setSwapSlippageBPS(
        uint256 _swapSlippageBPS
    ) external onlyManagement {
        require(_swapSlippageBPS <= MAX_BPS);
        swapSlippageBPS = _swapSlippageBPS;
    }

    /*//////////////////////////////////////////////////////////////
                EMERGENCY
    //////////////////////////////////////////////////////////////*/

    /// @notice In case of an emergencyWithdraw with fees, management needs to call a report right after (ideally bundled).
    function _emergencyWithdraw(uint256 _amount) internal override {
        if (_amount == type(uint256).max) {
            _amount = _valueOfVault() * SCALER;
        }
        _freeFunds(_amount);
    }

    /// @notice If possible, always call emergencyWithdraw() instead of this. This function is to be called only if emergencyWithdraw() were to ever revert:
    ///     In that case, management needs to first shutdown the strategy, then call emergencyWithdrawDirect() with off-chain calculated amounts,
    ///     and then immediately call a report. In case of an emergencyWithdraw with fees, management needs to call a report right after (ideally bundled).
    /// @param _sharesVault the amount of VAULT shares that should be redeemed.
    /// @param _usePSM Set this to true to use the PSM to swap (preferred). Otherwise this will use Uniswap to swap (emergency).
    /// @param _swapAmount Amount in USDC.
    function emergencyWithdrawDirect(
        uint256 _sharesVault,
        bool _usePSM,
        uint256 _swapAmount
    ) external onlyEmergencyAuthorized {
        if (_sharesVault > 0) {
            uint256 currentBalance = _balanceOfVault();
            if (_sharesVault > currentBalance) {
                _sharesVault = currentBalance;
            }
            IVault(VAULT).redeem(_sharesVault, address(this), address(this));
        }
        if (_swapAmount == 0) return;

        if (_swapAmount == type(uint256).max) {
            _swapAmount = _balanceOfUSDC();
        }

        if (_usePSM) {
            IPSM(PSM).sellGem(address(this), _swapAmount); //swapAmount in USDC
        } else {
            _swapFrom(
                USDC,
                address(asset),
                _swapAmount,
                ((_swapAmount * (MAX_BPS - swapSlippageBPS)) / MAX_BPS) * SCALER
            );
        }
    }
}
