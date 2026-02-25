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
    address public vault = 0x0868076663Bbc6638ceDd27704cc8F0Fa53d5b81;
    address public depositor = 0x696d02Db93291651ED510704c9b286841d506987;
    address public usdc_one = 0xBe53A109B494E5c9f97b9Cd39Fe969BE68BF6204;

    function run() external {
        vm.startBroadcast();

        RemappingOracle remappingOracle = RemappingOracle(0x937fd1c92c06deC5deadAE1464eBD797c2509823);
        console.log("Remapping Oracle deployed to ", address(remappingOracle));

        //IAprOracle(aprOracle).setOracle(address(0x9e0A5943dFc1A85B48C191aa7c10487297aA675b), address(remappingOracle));
        //IAprOracle(aprOracle).setOracle(address(0x48E66D65006007ef62B50735D070fc30d0242a93), address(remappingOracle));
        //IAprOracle(aprOracle).setOracle(address(0xBc65ad17c5C0a2A4D159fa5a503f4992c7B545FE), address(remappingOracle));

        //remappingOracle.setRemapping(address(0xBc65ad17c5C0a2A4D159fa5a503f4992c7B545FE), address(0x3F2dE801629116A83B9734bB72012A554e01CfC1));

        USDCToUSDS usdcToUsds = new USDCToUSDS(vault, "USDC To SKY USDS Depositor");
        usdcToUsds.setAllowed(depositor, true);
        usdcToUsds.setAllowed(usdc_one, true);
        console.log("USDC To sUSDS Depositor deployed to ", address(usdcToUsds));

        IStrategyInterface(address(usdcToUsds)).setProfitMaxUnlockTime(0);
        IStrategyInterface(address(usdcToUsds)).setPerformanceFeeRecipient(0x5A74Cb32D36f2f517DB6f7b0A0591e09b22cDE69);
        IStrategyInterface(address(usdcToUsds)).setPerformanceFee(0);
        IStrategyInterface(address(usdcToUsds)).setKeeper(0x604e586F17cE106B64185A7a0d2c1Da5bAce711E);
        IStrategyInterface(address(usdcToUsds)).setPendingManagement(0x16388463d60FFE0661Cf7F1f31a7D658aC790ff7);

        //RemappingOracle remappingOracle = RemappingOracle(0x282fB12F1D498766ef93423E10D2F2Ece9dEc8Aa);
        console.log("Remapping Oracle deployed to ", address(remappingOracle));

        IAprOracle(aprOracle).setOracle(address(usdcToUsds), address(remappingOracle));

        ICommonReportTrigger(commonReportTrigger).setCustomStrategyTrigger(address(usdcToUsds), address(0xb9F57B62Cbe9463da16E5b75e3B809321a0eA871));
        vm.stopBroadcast();
    }
}