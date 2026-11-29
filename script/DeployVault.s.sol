// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Script, console } from "forge-std/Script.sol";
import { AutoPayVault } from "../src/AutoPayVault.sol";
import { IPayable } from "@reactive/src/interfaces/IPayable.sol";

/// @notice Deploy AutoPayVault to Ethereum Sepolia testnet.
/// @dev Run after DeployReactive. CALLBACK_SENDER must be the deployed
/// ReactiveAutoPay address (immutable — getting it wrong means redeploying).
/// Env: SEPOLIA_CALLBACK_PROXY, CALLBACK_SENDER, VAULT_FUND_WEI.
/// Example:
///   source .env && forge script script/DeployVault.s.sol \
///     --rpc-url $SEPOLIA_RPC_URL --broadcast --verify --verifier sourcify
contract DeployVault is Script {
    function run() external {
        IPayable proxy = IPayable(
            payable(vm.envAddress("SEPOLIA_CALLBACK_PROXY"))
        );
        address sender = vm.envAddress("CALLBACK_SENDER");
        uint256 fund = vm.envUint("VAULT_FUND_WEI");

        vm.startBroadcast();
        AutoPayVault vault = new AutoPayVault{ value: fund }(proxy, sender);
        vm.stopBroadcast();

        console.log("AutoPayVault deployed at:", address(vault));
        console.log("Owner:", vault.owner());
        console.log("Callback sender:", vault._CALLBACK_SENDER());
        console.log("Service provider (proxy):", address(vault._SERVICE_PROVIDER()));
    }
}
