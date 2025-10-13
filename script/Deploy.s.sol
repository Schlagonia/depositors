// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.18;

import{Script} from "forge-std/Script.sol";
import {DAIToUSDS} from "../src/DAIToUSDS.sol";
import {console} from "forge-std/console.sol";

contract Deploy is Script {

    address public vault = 0xE852Db931AC6F02490A32695f09EE79a31f53821;

    function run() external {
        vm.startBroadcast();

        DAIToUSDS daiToUsds = new DAIToUSDS(vault, "DAI To Yearn Term USDS");
        console.log("DAI To Yearn Term USDS deployed to ", address(daiToUsds));
        vm.stopBroadcast();
    }
}