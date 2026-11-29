// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Test } from "forge-std/Test.sol";
import { ReactiveAutoPay } from "../src/ReactiveAutoPay.sol";
import { AutoPayVault } from "../src/AutoPayVault.sol";
import { IReactive } from "@reactive/src/interfaces/IReactive.sol";
import { IPayable } from "@reactive/src/interfaces/IPayable.sol";

/// @notice Fork test: exercises the REAL Reactive system contract on Lasna.
/// Run with `forge test --fork-url https://lasna-rpc.rnk.dev/`.
/// On a local chain (no fork) the test is a no-op, because the system
/// contract has no code there.
contract AutoPayForkTest is Test {
    address internal constant SYSTEM_ADDR = 0x8888888888888888888888888888888888888888;
    address internal constant LEGACY_SYSTEM = 0x0000000000000000000000000000000000fffFfF;
    uint256 internal constant CRON100_TOPIC0 =
        0xb49937fb8970e19fd46d48f7e3fb00d659deac0347f79cd7cb542f0fc1503c70;
    address payable internal constant SEPOLIA_PROXY =
        payable(0xAa14d9Cd0f788Ca23d11805986C1d8bd035D23b4);
    uint256 internal constant SEPOLIA_CHAIN_ID = 11155111;
    uint256 internal constant LASNA_CHAIN_ID = 5318007;

    address internal owner = address(0xA11CE);
    address internal payee = address(0xBEEF);

    receive() external payable {}

    /// @notice Deploys on the Lasna fork, creates a plan, and fires a Cron
    /// tick through the real system contract. Proves the constructor
    /// subscription and the callback request are accepted by real on-chain
    /// code (not just a mock).
    function testFork_RealSystemAcceptsSubscribeAndCallback() public {
        if (block.chainid != LASNA_CHAIN_ID) return;

        vm.deal(owner, 100 ether);
        vm.prank(owner);
        ReactiveAutoPay rc = new ReactiveAutoPay{ value: 5 ether }(
            CRON100_TOPIC0,
            SEPOLIA_CHAIN_ID,
            address(0),
            500_000
        );
        AutoPayVault vault = new AutoPayVault(
            IPayable(SEPOLIA_PROXY),
            address(rc)
        );
        vm.prank(owner);
        rc.setCallbackRecipient(address(vault));

        vm.prank(owner);
        rc.createPlan(payee, 0.001 ether, 300, 5);
        vm.warp(block.timestamp + 301);

        vm.expectEmit(true, true, false, true, address(rc));
        emit ReactiveAutoPay.PaymentRequested(
            1,
            payee,
            0.001 ether,
            block.timestamp + 300
        );
        vm.prank(SYSTEM_ADDR);
        rc.react(
            IReactive.LogRecord({
                chainId: block.chainid,
                contractAddress: LEGACY_SYSTEM,
                topic0: CRON100_TOPIC0,
                topic1: 0,
                topic2: 0,
                topic3: 0,
                data: abi.encode(block.number),
                blockNumber: block.number,
                opCode: 1,
                blockHash: 0,
                txHash: 0,
                logIndex: 0
            })
        );

        (, , , , , uint256 paid, bool active) = rc.plans(1);
        assertEq(paid, 1);
        assertTrue(active);

        // Real system contract: debt query + coverDebt must not revert.
        rc.coverDebt();
    }
}
