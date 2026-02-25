// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.18;

import "forge-std/console2.sol";
import {Setup, ERC20, IStrategyInterface} from "./utils/Setup.sol";
import {IPSM} from "../interfaces/IPSM.sol";

contract OperationTest is Setup {
    function setUp() public virtual override {
        super.setUp();
    }

    function test_setupStrategyOK() public {
        console2.log("address of strategy", address(strategy));
        assertTrue(address(0) != address(strategy));
        assertEq(strategy.asset(), address(asset));
        assertEq(strategy.management(), management);
        assertEq(strategy.performanceFeeRecipient(), performanceFeeRecipient);
        assertEq(strategy.keeper(), keeper);
        // TODO: add additional check on strat params
    }

    function test_operation(uint256 _amount) public {
        vm.assume(_amount > minFuzzAmount && _amount < maxFuzzAmount);

        // Deposit into strategy
        mintAndDepositIntoStrategy(strategy, user, _amount);

        assertEq(strategy.totalAssets(), _amount, "!totalAssets");

        // Earn Interest
        skip(1 days);

        // Report profit
        vm.prank(keeper);
        (uint256 profit, uint256 loss) = strategy.report();

        // Check return Values
        assertGe(profit, 0, "!profit");
        assertEq(loss, 0, "!loss");

        skip(strategy.profitMaxUnlockTime());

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

    function test_profitableReport(
        uint256 _amount,
        uint16 _profitFactor
    ) public {
        vm.assume(_amount > minFuzzAmount && _amount < maxFuzzAmount);
        _profitFactor = uint16(bound(uint256(_profitFactor), 10, MAX_BPS - 10));

        // Deposit into strategy
        mintAndDepositIntoStrategy(strategy, user, _amount);

        assertEq(strategy.totalAssets(), _amount, "!totalAssets");

        // Earn Interest
        skip(1 days);

        // TODO: implement logic to simulate earning interest.
        uint256 toAirdrop = (_amount * _profitFactor) / MAX_BPS;
        airdrop(asset, address(strategy), toAirdrop);

        // Report profit
        vm.prank(keeper);
        (uint256 profit, uint256 loss) = strategy.report();

        // Check return Values
        assertGe(profit, toAirdrop, "!profit");
        assertEq(loss, 0, "!loss");

        skip(strategy.profitMaxUnlockTime());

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

    function test_profitableReport_withFees(
        uint256 _amount,
        uint16 _profitFactor
    ) public {
        vm.assume(_amount > minFuzzAmount && _amount < maxFuzzAmount);
        _profitFactor = uint16(bound(uint256(_profitFactor), 10, MAX_BPS - 10));

        // Set protocol fee to 0 and perf fee to 10%
        setFees(0, 1_000);

        // Deposit into strategy
        mintAndDepositIntoStrategy(strategy, user, _amount);

        assertEq(strategy.totalAssets(), _amount, "!totalAssets");

        // Earn Interest
        skip(1 days);

        // TODO: implement logic to simulate earning interest.
        uint256 toAirdrop = (_amount * _profitFactor) / MAX_BPS;
        airdrop(asset, address(strategy), toAirdrop);

        // Report profit
        vm.prank(keeper);
        (uint256 profit, uint256 loss) = strategy.report();

        // Check return Values
        assertGe(profit, toAirdrop, "!profit");
        assertEq(loss, 0, "!loss");

        skip(strategy.profitMaxUnlockTime());

        // Get the expected fee
        uint256 expectedShares = (profit * 1_000) / MAX_BPS;

        assertEq(strategy.balanceOf(performanceFeeRecipient), expectedShares);

        uint256 balanceBefore = asset.balanceOf(user);

        // Withdraw all funds
        vm.prank(user);
        strategy.redeem(_amount, user, user);

        assertGe(
            asset.balanceOf(user),
            balanceBefore + _amount,
            "!final balance"
        );

        vm.prank(performanceFeeRecipient);
        strategy.redeem(
            expectedShares,
            performanceFeeRecipient,
            performanceFeeRecipient
        );

        checkStrategyTotals(strategy, 0, 0, 0);

        assertGe(
            asset.balanceOf(performanceFeeRecipient),
            expectedShares,
            "!perf fee out"
        );
    }

    function test_tendTrigger(uint256 _amount) public {
        vm.assume(_amount > minFuzzAmount && _amount < maxFuzzAmount);

        (bool trigger, ) = strategy.tendTrigger();
        assertTrue(!trigger);

        // Deposit into strategy
        mintAndDepositIntoStrategy(strategy, user, _amount);

        (trigger, ) = strategy.tendTrigger();
        assertTrue(!trigger);

        // Skip some time
        skip(1 days);

        (trigger, ) = strategy.tendTrigger();
        assertTrue(!trigger);

        vm.prank(keeper);
        strategy.report();

        (trigger, ) = strategy.tendTrigger();
        assertTrue(!trigger);

        // Unlock Profits
        skip(strategy.profitMaxUnlockTime());

        (trigger, ) = strategy.tendTrigger();
        assertTrue(!trigger);

        vm.prank(user);
        strategy.redeem(_amount, user, user);

        (trigger, ) = strategy.tendTrigger();
        assertTrue(!trigger);
    }
    /**    // Test that small amounts below WAD threshold are not deployed
    function test_harvestBelowWADThreshold() public {
        // First deposit a normal amount to establish a position
        uint256 initialDeposit = minFuzzAmount * 10;
        mintAndDepositIntoStrategy(strategy, user, initialDeposit);

        // Skip some time for health check
        skip(1 days);

        // Now give strategy a small amount below 1 WAD
        uint256 smallAmount = 1e6; // 0.1 USDC
        airdrop(asset, address(strategy), smallAmount);

        // Get balance before report
        uint256 idleBalanceBefore = asset.balanceOf(address(strategy));

        // Report - small amount should stay idle and not be deployed
        vm.prank(keeper);
        strategy.report();

        // Get balance after report
        uint256 idleBalanceAfter = asset.balanceOf(address(strategy));

        // The small amount should remain idle (not deployed to vault)
        // It should be at least the small amount we added
        assertGe(
            idleBalanceAfter,
            smallAmount,
            "Small amount should remain idle"
        );
    }
*/
    // Test deposit limit respects vault maxDeposit
    function test_depositLimitRespectsVaultMax() public {
        // Get current deposit limit
        uint256 depositLimit = strategy.availableDepositLimit(user);

        // The limit should be constrained by either strategy depositLimit or vault maxDeposit
        assertTrue(depositLimit >= 0, "Deposit limit should be non-negative");

        // If PSM fees are zero, deposit should be allowed
        uint256 psmTin = IPSM(0xf6e72Db5454dd049d0788e411b06CfAF16853042).tin();
        uint256 psmTout = IPSM(0xf6e72Db5454dd049d0788e411b06CfAF16853042)
            .tout();

        if (psmTin == 0 && psmTout == 0) {
            assertTrue(
                depositLimit > 0,
                "Should allow deposits when PSM fees are zero"
            );
        } else {
            assertEq(
                depositLimit,
                0,
                "Should block deposits when PSM fees are non-zero"
            );
        }
    }

    // Test withdraw limit calculation includes vault assets
    function test_withdrawLimitCalculation() public {
        uint256 depositAmount = minFuzzAmount * 10;

        // Deposit first
        mintAndDepositIntoStrategy(strategy, user, depositAmount);

        // Get withdraw limit
        uint256 withdrawLimit = strategy.availableWithdrawLimit(user);

        // Withdraw limit should include both idle assets and vault withdrawable
        assertTrue(
            withdrawLimit > 0,
            "Should have available withdraw limit after deposit"
        );

        // The withdraw limit should be reasonable (may be affected by vault limits)
        // Just verify we can withdraw something
        uint256 withdrawAmount = withdrawLimit > depositAmount
            ? depositAmount
            : withdrawLimit;

        if (withdrawAmount > 0) {
            vm.prank(user);
            strategy.redeem(withdrawAmount, user, user);

            // Verify the withdrawal worked
            assertTrue(
                asset.balanceOf(user) > 0,
                "User should have received assets"
            );
        }
    }
}
