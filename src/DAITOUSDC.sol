
// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.18;

import {BaseHealthCheck, ERC20} from "@periphery/Bases/HealthCheck/BaseHealthCheck.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {UniswapV3Swapper} from "@periphery/swappers/UniswapV3Swapper.sol";

import {IExchange, IPSM} from "./interfaces/IPSM.sol";
import {IStrategyInterface as IVault} from "./interfaces/IStrategyInterface.sol";

contract DAIToUSDC is BaseHealthCheck, UniswapV3Swapper {
    using SafeERC20 for ERC20;

    uint256 public depositLimit; //in 1e6
    uint256 public maxAcceptableFeeOutPSM; //in WAD
    uint256 public swapSlippageBPS; //in BPS
    
    address private constant USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address private constant PSM = 0xf6e72Db5454dd049d0788e411b06CfAF16853042; //LITE-PSM
    address private constant pocket = 0x37305B1cD40574E4C5Ce33f8e8306Be057fD7341;
    address private constant pool = 0x5777d92f208679DB4b9778590Fa3CAB3aC9e2168;

    address public immutable VAULT;
    
    uint256 private constant SCALER = 1e12;
    uint256 private constant WAD = 1e18;

    constructor(address _asset, string memory _name, address _vault) BaseHealthCheck(_asset, _name) {
        VAULT = _vault;
        depositLimit = 100e6 * 1e18; //100M DAI deposit limit to start with
        //use setMaxAcceptableFeeOutPSM(0) to force swap through Uniswap
        maxAcceptableFeeOutPSM = 5e14 + 1; //0.05% expressed in WAD. If the PSM fee out is equal or bigger than this amount, it is probably better to swap through the uniswap pool, accepting slippage.
        swapSlippageBPS = 50; //0.5% expressed in BPS. Allow a slippage of 0.5% for swapping through uniswap.

        // Set uni swapper values
        base = _asset;
        _setUniFees(_asset, USDC, 100);

        //approvals:
        ERC20(_asset).safeApprove(PSM, type(uint).max); //approve the PSM
        ERC20(USDC).safeApprove(PSM, type(uint).max); //approve the PSM
        ERC20(USDC).safeApprove(VAULT, type(uint).max);
    }

    /*//////////////////////////////////////////////////////////////
                INTERNAL
    //////////////////////////////////////////////////////////////*/

    function availableDepositLimit(address /*_owner*/) public view override returns (uint256) {
        if (IPSM(PSM).tin() == 0 && IPSM(PSM).tout() == 0) { //only allow deposits if PSM fee in and fee out are 0
            uint256 totalDeposits = TokenizedStrategy.totalAssets();
            if (depositLimit > totalDeposits) {
                return depositLimit - totalDeposits;
            } else {
                return 0;
            }
        } else {
            return 0;
        }
    }

    function _deployFunds(uint256 _amount) internal override {
        IPSM(PSM).buyGem(address(this), _amount/SCALER); //swap DAI --> USDC 1:1 through PSM (in USDC amount)
        IVault(VAULT).deposit(_balanceUSDC(), address(this));
    }

    function availableWithdrawLimit(address /*_owner*/) public view override returns (uint256) {
        if (IPSM(PSM).tout() >= maxAcceptableFeeOutPSM) {
            return _balanceAsset() + asset.balanceOf(pool);
        } else {
            return type(uint256).max;
        }
    }

    function _freeFunds(uint256 _amount) internal override {
        uint256 amountUSDC = _amount / SCALER;
        IVault(VAULT).withdraw(amountUSDC, address(this), address(this)); //VAULT --> USDC
        uint256 feeOut = IPSM(PSM).tout(); //in WAD
        if (feeOut >= maxAcceptableFeeOutPSM) { //if PSM fee is not 0
            _swapFrom(USDC, address(asset), amountUSDC, _amount * (MAX_BPS - swapSlippageBPS) / MAX_BPS); //swap USDC --> DAI through Uniswap (in USDC amount)
        } else {
            IPSM(PSM).sellGem(address(this), amountUSDC); //swap DAI --> USDC 1:1 through PSM (in USDC amount). Need to account for fees that will be added on top.
        }
    }

    function _harvestAndReport() internal override returns (uint256 _totalAssets) {
        uint256 currentBalance;
        if (!TokenizedStrategy.isShutdown()) {
            currentBalance = _balanceAsset();
            if (currentBalance > 0 && availableDepositLimit(address(this)) > currentBalance) {
                IPSM(PSM).buyGem(address(this), currentBalance / SCALER); //swap DAI --> USDC 1:1 through PSM (in USDC amount)
            }
        }

        currentBalance = _balanceUSDC();
        if (currentBalance > 0) {
            IVault(VAULT).deposit(currentBalance, address(this)); //USDC --> VAULT
        }

        _totalAssets = _balanceAsset() + IVault(VAULT).convertToAssets(_balanceVault()) * SCALER;
    }

    function _balanceAsset() internal view returns (uint256) {
        return asset.balanceOf(address(this));
    }

    function _balanceUSDC() internal view returns (uint256) {
        return ERC20(USDC).balanceOf(address(this));
    }

    function _balanceVault() internal view returns (uint256) {
        return ERC20(VAULT).balanceOf(address(this));
    }

    // Set the deposit limit in 1e6 units. Set this to 0 to disallow deposits.
    function setDepositLimit(uint256 _depositLimit) external onlyManagement {
        depositLimit = _depositLimit;
    }

    // Set the maximum acceptable fee out of the PSM before we automatically switch to Uniswap swapping.
    // Set this to 0 to force swapping through uniswap
    function setMaxAcceptableFeeOutPSM(uint256 _maxAcceptableFeeOutPSM) external onlyManagement {
        require(_maxAcceptableFeeOutPSM <= WAD);
        maxAcceptableFeeOutPSM = _maxAcceptableFeeOutPSM;
    }
    
    // Set the slippage for deposits in basis points.
    function setSwapSlippageBPS(uint256 _swapSlippageBPS) external onlyManagement {
        require(_swapSlippageBPS <= MAX_BPS);
        swapSlippageBPS = _swapSlippageBPS;
    }

    /*//////////////////////////////////////////////////////////////
                EMERGENCY
    //////////////////////////////////////////////////////////////*/

    /// @notice In case of an emergencyWithdraw with fees, management needs to call a report right after (ideally bundled).
    function _emergencyWithdraw(uint256 _amount) internal override {
        uint256 currentBalance = _balanceVault();
        if (_amount > currentBalance) {
            _amount = currentBalance;
        }
        _freeFunds(IVault(VAULT).convertToAssets(_amount) * SCALER);
    }

    /// @notice If possible, always call emergencyWithdraw() instead of this. This function is to be called only if emergencyWithdraw() were to ever revert: In that case, management needs to first shutdown the strategy, then call emergencyWithdrawDirect() with off-chain calculated amounts, and then immediately call a report. In case of an emergencyWithdraw with fees, management needs to call a report right after (ideally bundled).
    /// @param _sharesVault the amount of VAULT shares that should be redeemed.
    /// @param _usePSM Set this to true to use the PSM to swap (preferred). Otherwise this will use Uniswap to swap (emergency).
    /// @param _swapAmount Amount in USDC.
    function emergencyWithdrawDirect(uint256 _sharesVault, bool _usePSM, uint256 _swapAmount) external onlyManagement {
        if (_sharesVault > 0) {
            uint256 currentBalance = _balanceVault();
            if (_sharesVault > currentBalance) {
                _sharesVault = currentBalance;
            }
            IVault(VAULT).redeem(_sharesVault, address(this), address(this));
        }
        if (_swapAmount == 0) return;

        if (_swapAmount == type(uint256).max) {
            _swapAmount = _balanceUSDC();
        }
        
        if (_usePSM) {
            IPSM(PSM).sellGem(address(this), _swapAmount); //swapAmount in USDC
        } else {
            _swapFrom(USDC, address(asset), _swapAmount, _swapAmount * (MAX_BPS - swapSlippageBPS) / MAX_BPS * SCALER);
        }
    }
}