// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Script, console } from "forge-std/Script.sol";
import { ReactiveAutoPay } from "../src/ReactiveAutoPay.sol";

/// @notice Deploy ReactiveAutoPay to Reactive Lasna testnet.
/// @dev Run first. The vault is deployed separately to Sepolia, then the
/// recipient is set with `cast send <RC> "setCallbackRecipient(address)" <VAULT>`.
/// Env: CRON100_TOPIC0, SEPOLIA_CHAIN_ID, CALLBACK_RECIPIENT (address(0) on
/// first deploy), CALLBACK_GAS_LIMIT, RC_FUND_WEI.
/// Example:
///   source .env && forge script script/DeployReactive.s.sol \
///     --rpc-url $LASNA_RPC_URL --broadcast --verify --verifier sourcify
contract DeployReactive is Script {
    function run() external {
        uint256 cronTopic0 = vm.envUint("CRON100_TOPIC0");
        uint256 destChainId = vm.envUint("SEPOLIA_CHAIN_ID");
        address recipient = vm.envAddress("CALLBACK_RECIPIENT");
        uint64 gasLimit = uint64(vm.envUint("CALLBACK_GAS_LIMIT"));
        uint256 fund = vm.envUint("RC_FUND_WEI");

        vm.startBroadcast();
        ReactiveAutoPay rc = new ReactiveAutoPay{ value: fund }(
            cronTopic0,
            destChainId,
            recipient,
            gasLimit
        );
        vm.stopBroadcast();

        console.log("ReactiveAutoPay deployed at:", address(rc));
        console.log("Owner:", rc.owner());
        console.log("Cron topic0:", rc.cronTopic0());
        console.log("Dest chain id:", rc.destChainId());
        console.log("Callback recipient:", rc.callbackRecipient());
    }
}
