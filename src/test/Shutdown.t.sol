pragma solidity ^0.8.18;

import "forge-std/console2.sol";
import {Setup, ERC20, IStrategyInterface} from "./utils/Setup.sol";

contract ShutdownTest is Setup {
    function setUp() public virtual override {
        super.setUp();
    }

    function test_shutdownCanWithdraw(uint256 _amount) public {
        vm.assume(_amount > minFuzzAmount && _amount < maxFuzzAmount);

        // Deposit into strategy
        mintAndDepositIntoStrategy(strategy, user, _amount);

        assertEq(strategy.totalAssets(), _amount, "!totalAssets");

        // Earn Interest
        skip(1 days);

        // Shutdown the strategy
        vm.prank(emergencyAdmin);
        strategy.shutdownStrategy();

        assertEq(strategy.totalAssets(), _amount, "!totalAssets");

        // Make sure we can still withdraw the full amount
        uint256 balanceBefore = asset.balanceOf(user);

        // Withdraw all funds
        vm.prank(user);
        strategy.redeem(_amount, user, user);

        assertGe(
            asset.balanceOf(user),
            balanceBefore + _amount,
            "!final balance"
        );
    }

    function test_emergencyWithdraw_maxUint(uint256 _amount) public {
        vm.assume(_amount > minFuzzAmount && _amount < maxFuzzAmount);

        // Deposit into strategy
        mintAndDepositIntoStrategy(strategy, user, _amount);

        assertEq(strategy.totalAssets(), _amount, "!totalAssets");

        // Earn Interest
        skip(1 days);

        // Shutdown the strategy
        vm.prank(emergencyAdmin);
        strategy.shutdownStrategy();

        assertEq(strategy.totalAssets(), _amount, "!totalAssets");

        // should be able to pass uint 256 max and not revert.
        vm.prank(emergencyAdmin);
        strategy.emergencyWithdraw(type(uint256).max);

        // Make sure we can still withdraw the full amount
        uint256 balanceBefore = asset.balanceOf(user);

        // Withdraw all funds
        vm.prank(user);
        strategy.redeem(_amount, user, user);

        assertGe(
            asset.balanceOf(user),
            balanceBefore + _amount,
            "!final balance"
        );
    }
    /** 
    function test_emergencyWithdrawDirect(uint256 _amount) public {
        vm.assume(_amount > minFuzzAmount && _amount < maxFuzzAmount);

        // Deposit into strategy
        mintAndDepositIntoStrategy(strategy, user, _amount);

        assertEq(strategy.totalAssets(), _amount, "!totalAssets");

        // Earn Interest
        skip(1 days);

        // Shutdown the strategy
        vm.prank(emergencyAdmin);
        strategy.shutdownStrategy();

        // Test emergencyWithdrawDirect with PSM
        vm.prank(management);
        strategy.emergencyWithdrawDirect(0, true, type(uint256).max);

        // Make sure we can still withdraw the full amount
        uint256 balanceBefore = asset.balanceOf(user);

        // Withdraw all funds
        vm.prank(user);
        strategy.redeem(_amount, user, user);

        assertGe(
            asset.balanceOf(user),
            balanceBefore + _amount,
            "!final balance"
        );
    }

    function test_emergencyWithdrawDirect_uniswap(uint256 _amount) public {
        vm.assume(_amount > minFuzzAmount && _amount < maxFuzzAmount);

        // Deposit into strategy
        mintAndDepositIntoStrategy(strategy, user, _amount);

        assertEq(strategy.totalAssets(), _amount, "!totalAssets");

        // Earn Interest
        skip(1 days);

        // Shutdown the strategy
        vm.prank(emergencyAdmin);
        strategy.shutdownStrategy();

        // Test emergencyWithdrawDirect with Uniswap
        vm.prank(management);
        strategy.emergencyWithdrawDirect(0, false, type(uint256).max);

        // Make sure we can still withdraw the full amount
        uint256 balanceBefore = asset.balanceOf(user);

        // Withdraw all funds
        vm.prank(user);
        strategy.redeem(_amount, user, user);

        assertGe(
            asset.balanceOf(user),
            balanceBefore + _amount,
            "!final balance"
        );
    }

    // Test that emergencyWithdrawDirect requires emergency authorization
    function test_emergencyWithdrawDirectRequiresAuth() public {
        uint256 _amount = minFuzzAmount * 10;

        // Deposit into strategy
        mintAndDepositIntoStrategy(strategy, user, _amount);

        // Shutdown the strategy
        vm.prank(emergencyAdmin);
        strategy.shutdownStrategy();

        // Test that unauthorized users cannot call emergencyWithdrawDirect
        vm.prank(user);
        vm.expectRevert("!emergency authorized");
        strategy.emergencyWithdrawDirect(0, true, type(uint256).max);

        // Test that keeper cannot call it
        vm.prank(keeper);
        vm.expectRevert("!emergency authorized");
        strategy.emergencyWithdrawDirect(0, true, type(uint256).max);

        // Test that management CAN call it (management is emergency authorized)
        vm.prank(management);
        strategy.emergencyWithdrawDirect(0, true, type(uint256).max); // Should not revert

        // Test that emergencyAdmin CAN call it
        vm.prank(emergencyAdmin);
        strategy.emergencyWithdrawDirect(0, true, type(uint256).max); // Should not revert
    }

    // Test USDC balance is included in totalAssets
    function test_totalAssetsIncludesUSDC() public {
        uint256 depositAmount = minFuzzAmount * 10;

        // Deposit into strategy
        mintAndDepositIntoStrategy(strategy, user, depositAmount);

        // Get initial total assets
        uint256 initialAssets = strategy.totalAssets();
        assertEq(
            initialAssets,
            depositAmount,
            "Initial assets should match deposit"
        );

        // Give strategy some USDC directly (simulating partial withdrawal from vault)
        address USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
        uint256 usdcAmount = 1000e6; // 1000 USDC
        deal(USDC, address(strategy), usdcAmount);

        // Report to update totalAssets
        vm.prank(keeper);
        strategy.report();

        // Total assets should now include USDC balance (converted to DAI scale)
        uint256 newTotalAssets = strategy.totalAssets();
        uint256 expectedIncrease = usdcAmount * 1e12; // Scale USDC to DAI decimals

        // Allow for small rounding differences (up to 1 DAI)
        assertApproxEqAbs(
            newTotalAssets,
            initialAssets + expectedIncrease,
            1e18,
            "Total assets should include USDC balance"
        );
    }
*/
}
