// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.18;

import{Script} from "forge-std/Script.sol";
import {DAIToUSDC} from "../src/DAITOUSDC.sol";
import {RemappingOracle} from "../src/periphery/RemappingOracle.sol";
import {console} from "forge-std/console.sol";

interface IAprOracle {
    function setOracle(address _strategy, address _oracle) external;
}
contract Deploy is Script {

    address public aprOracle = 0x1981AD9F44F2EA9aDd2dC4AD7D075c102C70aF92;
    address public asset = 0x6B175474E89094C44Da98b954EedeAC495271d0F;
    address public vault = 0xBe53A109B494E5c9f97b9Cd39Fe969BE68BF6204;
    address public depositor = 0x028eC7330ff87667b6dfb0D94b954c820195336c;

    function run() external {
        vm.startBroadcast();

        //DAIToUSDC daiToUsdc = new DAIToUSDC(asset, "DAI To USDC-1 Depositor", vault, depositor);
        //console.log("DAI To USDC-1 Depositor deployed to ", address(daiToUsdc));

        RemappingOracle remappingOracle = new RemappingOracle();
        console.log("Remapping Oracle deployed to ", address(remappingOracle));

        remappingOracle.setRemapping(address(0xfF03Dce6d95aa7a30B75EFbaFD11384221B9f9B5), address(0xBe53A109B494E5c9f97b9Cd39Fe969BE68BF6204));
        IAprOracle(aprOracle).setOracle(address(0xfF03Dce6d95aa7a30B75EFbaFD11384221B9f9B5), address(remappingOracle));
        vm.stopBroadcast();
    }
}