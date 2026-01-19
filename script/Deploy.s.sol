// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.18;

import{Script} from "forge-std/Script.sol";
import {DAIToUSDC} from "../src/DAITOUSDC.sol";
import {RemappingOracle} from "../src/periphery/RemappingOracle.sol";
import {console} from "forge-std/console.sol";
import {USDCToUSDS} from "../src/USDCToUSDS.sol";
import {IStrategyInterface} from "../src/interfaces/IStrategyInterface.sol";
interface IAprOracle {
    function setOracle(address _strategy, address _oracle) external;
}
interface ICommonReportTrigger {
    function setCustomStrategyTrigger(address _strategy, address _trigger) external;
}
contract Deploy is Script {

    address public aprOracle = 0x1981AD9F44F2EA9aDd2dC4AD7D075c102C70aF92;
    address public commonReportTrigger = 0xf8dF17a35c88AbB25e83C92f9D293B4368b9D52D;
    address public vault = 0xa3931d71877C0E7a3148CB7Eb4463524FEc27fbD;
    address public depositor = 0x696d02Db93291651ED510704c9b286841d506987;

    function run() external {
        vm.startBroadcast();

        USDCToUSDS usdcToUsds = new USDCToUSDS(vault, "USDC To sUSDS Depositor", depositor);
        console.log("USDC To sUSDS Depositor deployed to ", address(usdcToUsds));

        IStrategyInterface(address(usdcToUsds)).setProfitMaxUnlockTime(0);
        IStrategyInterface(address(usdcToUsds)).setPerformanceFeeRecipient(0x5A74Cb32D36f2f517DB6f7b0A0591e09b22cDE69);
        IStrategyInterface(address(usdcToUsds)).setPerformanceFee(0);
        IStrategyInterface(address(usdcToUsds)).setKeeper(0x604e586F17cE106B64185A7a0d2c1Da5bAce711E);
        IStrategyInterface(address(usdcToUsds)).setPendingManagement(0x16388463d60FFE0661Cf7F1f31a7D658aC790ff7);

        RemappingOracle remappingOracle = RemappingOracle(0x282fB12F1D498766ef93423E10D2F2Ece9dEc8Aa);
        console.log("Remapping Oracle deployed to ", address(remappingOracle));

        IAprOracle(aprOracle).setOracle(address(usdcToUsds), address(remappingOracle));

        ICommonReportTrigger(commonReportTrigger).setCustomStrategyTrigger(address(usdcToUsds), address(0xb9F57B62Cbe9463da16E5b75e3B809321a0eA871));
        vm.stopBroadcast();
    }
}