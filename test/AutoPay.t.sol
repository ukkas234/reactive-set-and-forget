// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { Test } from "forge-std/Test.sol";
import { ReactiveAutoPay } from "../src/ReactiveAutoPay.sol";
import { AutoPayVault } from "../src/AutoPayVault.sol";
import { IReactive } from "@reactive/src/interfaces/IReactive.sol";
import { ISystemContract } from "@reactive/src/interfaces/ISystemContract.sol";
import { IPayable } from "@reactive/src/interfaces/IPayable.sol";

/// @notice Tests for ReactiveAutoPay + AutoPayVault.
/// Runs both locally (`forge test`) and against a Lasna fork
/// (`forge test --fork-url https://lasna-rpc.rnk.dev/`). On a local chain the
/// system contract address holds no code, so a mock is etched there (Foundry
/// reverts calls to non-contract addresses); the fork run in
/// AutoPayFork.t.sol exercises the real system contract instead.
contract AutoPayTest is Test {
    address payable internal constant SYSTEM_ADDR =
        payable(0x8888888888888888888888888888888888888888);
    address internal constant LEGACY_SYSTEM = 0x0000000000000000000000000000000000fffFfF;
    uint256 internal constant CRON100_TOPIC0 =
        0xb49937fb8970e19fd46d48f7e3fb00d659deac0347f79cd7cb542f0fc1503c70;
    address payable internal constant SEPOLIA_PROXY =
        payable(0xAa14d9Cd0f788Ca23d11805986C1d8bd035D23b4);
    uint256 internal constant SEPOLIA_CHAIN_ID = 11155111;

    address internal owner = address(0xA11CE);
    address internal payee = address(0xBEEF);

    ReactiveAutoPay internal rc;
    AutoPayVault internal vault;

    receive() external payable {}

    function setUp() public {
        vm.deal(address(this), 100 ether);
        vm.deal(owner, 100 ether);
        // Local chains have no code at the system address; etch a mock so
        // subscribe / requestCallback / debt calls succeed.
        MockSystem mock = new MockSystem();
        vm.etch(SYSTEM_ADDR, address(mock).code);
        vm.prank(owner);
        rc = new ReactiveAutoPay{ value: 1 ether }(
            CRON100_TOPIC0,
            SEPOLIA_CHAIN_ID,
            address(0),
            500_000
        );
        vault = new AutoPayVault(IPayable(SEPOLIA_PROXY), address(rc));
        vm.prank(owner);
        rc.setCallbackRecipient(address(vault));
        vm.deal(address(vault), 0.01 ether);
    }

    // ---------- plan lifecycle ----------

    function testCreatePlan() public {
        vm.prank(owner);
        uint256 id = rc.createPlan(payee, 0.001 ether, 300, 5);
        assertEq(id, 1);
        (
            address p,
            uint256 amount,
            uint256 interval,
            uint256 nextDue,
            uint256 maxP,
            uint256 paid,
            bool active
        ) = rc.plans(1);
        assertEq(p, payee);
        assertEq(amount, 0.001 ether);
        assertEq(interval, 300);
        assertEq(nextDue, block.timestamp + 300);
        assertEq(maxP, 5);
        assertEq(paid, 0);
        assertTrue(active);
        assertEq(rc.activePlanCount(), 1);
    }

    function testCreatePlanValidations() public {
        vm.startPrank(owner);
        vm.expectRevert(ReactiveAutoPay.ZeroPayee.selector);
        rc.createPlan(address(0), 0.001 ether, 300, 5);
        vm.expectRevert(ReactiveAutoPay.ZeroAmount.selector);
        rc.createPlan(payee, 0, 300, 5);
        vm.expectRevert(
            abi.encodeWithSelector(ReactiveAutoPay.IntervalTooShort.selector, 59)
        );
        rc.createPlan(payee, 0.001 ether, 59, 5);
        vm.expectRevert(ReactiveAutoPay.ZeroMaxPayments.selector);
        rc.createPlan(payee, 0.001 ether, 300, 0);
        vm.stopPrank();
    }

    function testCreatePlanOnlyOwner() public {
        vm.expectRevert(
            abi.encodeWithSignature("NotOwner(address)", address(this))
        );
        rc.createPlan(payee, 0.001 ether, 300, 5);
    }

    function testMaxPlans() public {
        vm.startPrank(owner);
        for (uint256 i = 0; i < 8; ++i) {
            rc.createPlan(payee, 0.001 ether, 300, 5);
        }
        assertEq(rc.activePlanCount(), 8);
        vm.expectRevert(
            abi.encodeWithSelector(ReactiveAutoPay.TooManyPlans.selector, 8)
        );
        rc.createPlan(payee, 0.001 ether, 300, 5);
        vm.stopPrank();
    }

    function testPauseResumeCancel() public {
        vm.prank(owner);
        uint256 id = rc.createPlan(payee, 0.001 ether, 300, 5);
        vm.prank(owner);
        rc.pausePlan(id);
        (, , , , , , bool active) = rc.plans(id);
        assertFalse(active);

        // Paused plan does not fire on a tick.
        vm.warp(block.timestamp + 301);
        vm.prank(SYSTEM_ADDR);
        rc.react(_cronLog());
        (, , , , , uint256 paid, ) = rc.plans(id);
        assertEq(paid, 0);

        // Resume resets nextDue to one full interval from now.
        vm.prank(owner);
        rc.resumePlan(id);
        (, , , uint256 nextDue, , , bool activeAfter) = rc.plans(id);
        assertTrue(activeAfter);
        assertEq(nextDue, block.timestamp + 300);

        // Cancel deletes the plan.
        vm.prank(owner);
        rc.cancelPlan(id);
        (address p, , , , , , ) = rc.plans(id);
        assertEq(p, address(0));
    }

    function testSetCallbackRecipient() public {
        address next = address(0xCA11);
        vm.prank(owner);
        rc.setCallbackRecipient(next);
        assertEq(rc.callbackRecipient(), next);
        vm.prank(owner);
        vm.expectRevert(ReactiveAutoPay.ZeroRecipient.selector);
        rc.setCallbackRecipient(address(0));
    }

    function testSetCallbackGasLimit() public {
        vm.prank(owner);
        rc.setCallbackGasLimit(200_000);
        assertEq(rc.callbackGasLimit(), 200_000);
        vm.prank(owner);
        vm.expectRevert(
            abi.encodeWithSelector(
                ReactiveAutoPay.GasLimitTooLow.selector,
                99_999
            )
        );
        rc.setCallbackGasLimit(99_999);
    }

    // ---------- react() ----------

    function testReactIgnoresNonCron() public {
        vm.prank(owner);
        rc.createPlan(payee, 0.001 ether, 300, 5);
        vm.warp(block.timestamp + 301);
        IReactive.LogRecord memory log_ = _cronLog();
        log_.topic0 = 0xdead;
        vm.prank(SYSTEM_ADDR);
        rc.react(log_);
        (, , , , , uint256 paid, ) = rc.plans(1);
        assertEq(paid, 0);
    }

    function testReactIgnoresNonSystemCaller() public {
        vm.prank(owner);
        rc.createPlan(payee, 0.001 ether, 300, 5);
        vm.warp(block.timestamp + 301);
        vm.expectRevert(
            abi.encodeWithSignature(
                "NotAuthorized(address,address)",
                address(this),
                SYSTEM_ADDR
            )
        );
        rc.react(_cronLog());
    }

    function testReactRequestsCallbackForDuePlan() public {
        vm.prank(owner);
        rc.createPlan(payee, 0.001 ether, 300, 5);
        vm.warp(block.timestamp + 301);
        uint256 t = block.timestamp;
        uint256 expectedNextDue = t + 300;

        bytes memory expectedPayload = abi.encodeWithSignature(
            "executePayment(address,uint256,address,uint256)",
            address(0),
            1,
            payee,
            0.001 ether
        );
        ISystemContract.CallbackConfiguration_V_1_0 memory cfg = ISystemContract
            .CallbackConfiguration_V_1_0({
                chainId: SEPOLIA_CHAIN_ID,
                recipient: address(vault),
                gasLimit: 500_000,
                payload: expectedPayload
            });
        vm.expectCall(
            SYSTEM_ADDR,
            abi.encodeCall(ISystemContract.requestCallbackV_1_0, (cfg))
        );
        vm.expectEmit(true, true, false, true, address(rc));
        emit ReactiveAutoPay.PaymentRequested(
            1,
            payee,
            0.001 ether,
            expectedNextDue
        );
        vm.prank(SYSTEM_ADDR);
        rc.react(_cronLog());

        (, , , uint256 nextDue, , uint256 paid, bool active) = rc.plans(1);
        assertEq(paid, 1);
        assertEq(nextDue, expectedNextDue);
        assertTrue(active);
        // The mock recorded exactly one callback request with the right args.
        MockSystem sys = MockSystem(SYSTEM_ADDR);
        assertEq(sys.callbackCount(), 1);
        assertEq(sys.lastChainId(), SEPOLIA_CHAIN_ID);
        assertEq(sys.lastRecipient(), address(vault));
        assertEq(sys.lastGasLimit(), 500_000);
        assertEq(sys.lastPayloadHash(), keccak256(expectedPayload));
    }

    function testReactSkipsWhenRecipientUnset() public {
        vm.prank(owner);
        ReactiveAutoPay rc2 = new ReactiveAutoPay(
            CRON100_TOPIC0,
            SEPOLIA_CHAIN_ID,
            address(0),
            500_000
        );
        vm.prank(owner);
        rc2.createPlan(payee, 0.001 ether, 300, 5);
        vm.warp(block.timestamp + 301);
        vm.prank(SYSTEM_ADDR);
        rc2.react(_cronLog());
        (, , , , , uint256 paid, ) = rc2.plans(1);
        assertEq(paid, 0);
    }

    function testReactCompletesPlanAtMaxPayments() public {
        vm.prank(owner);
        rc.createPlan(payee, 0.001 ether, 300, 1);
        vm.warp(block.timestamp + 301);
        vm.prank(SYSTEM_ADDR);
        rc.react(_cronLog());
        (, , , , , uint256 paid, bool active) = rc.plans(1);
        assertEq(paid, 1);
        assertFalse(active);
        assertEq(rc.activePlanCount(), 0);

        // A second tick does not fire again.
        vm.warp(block.timestamp + 301);
        vm.prank(SYSTEM_ADDR);
        rc.react(_cronLog());
        (, , , , , uint256 paidAfter, ) = rc.plans(1);
        assertEq(paidAfter, 1);
    }

    function testCoverDebt() public {
        // The etched mock's debt() returns 0, so this is a no-op that must
        // not revert.
        rc.coverDebt();
    }

    // ---------- vault ----------

    function testVaultExecutePayment() public {
        uint256 before = payee.balance;
        vm.expectEmit(true, true, false, true, address(vault));
        emit AutoPayVault.PaymentExecuted(1, payee, 0.001 ether);
        vm.prank(SEPOLIA_PROXY);
        vault.executePayment(address(rc), 1, payee, 0.001 ether);
        assertEq(payee.balance, before + 0.001 ether);
    }

    function testVaultSkipsWhenUnderfunded() public {
        AutoPayVault poor = new AutoPayVault(
            IPayable(SEPOLIA_PROXY),
            address(rc)
        );
        vm.expectEmit(true, true, false, true, address(poor));
        emit AutoPayVault.PaymentSkipped(1, payee, 0.001 ether);
        vm.prank(SEPOLIA_PROXY);
        poor.executePayment(address(rc), 1, payee, 0.001 ether);
        assertEq(payee.balance, 0);
    }

    function testVaultRejectsNonProxy() public {
        vm.expectRevert(
            abi.encodeWithSignature(
                "NotAuthorized(address,address)",
                address(this),
                SEPOLIA_PROXY
            )
        );
        vault.executePayment(address(rc), 1, payee, 0.001 ether);
    }

    function testVaultRejectsWrongSender() public {
        address impostor = address(0x1234);
        vm.expectRevert(
            abi.encodeWithSignature(
                "CallbackNotAuthorized(address,address)",
                impostor,
                address(rc)
            )
        );
        vm.prank(SEPOLIA_PROXY);
        vault.executePayment(impostor, 1, payee, 0.001 ether);
    }

    function testVaultWithdraw() public {
        // The vault owner is this test contract (it deployed the vault).
        uint256 before = address(this).balance;
        vault.withdraw(0.005 ether);
        assertEq(address(this).balance, before + 0.005 ether);
        assertEq(address(vault).balance, 0.005 ether);
    }

    function testVaultWithdrawOnlyOwner() public {
        address stranger = address(0xBADD);
        vm.prank(stranger);
        vm.expectRevert(
            abi.encodeWithSignature("NotOwner(address)", stranger)
        );
        vault.withdraw(0.001 ether);
    }

    // ---------- Hydrogen review fixes ----------

    function testResumeCompletedPlanReverts() public {
        vm.prank(owner);
        uint256 id = rc.createPlan(payee, 0.001 ether, 300, 1);
        vm.warp(block.timestamp + 301);
        vm.prank(SYSTEM_ADDR);
        rc.react(_cronLog());
        (, , , , , uint256 paid, bool active) = rc.plans(id);
        assertEq(paid, 1);
        assertFalse(active);
        vm.prank(owner);
        vm.expectRevert(
            abi.encodeWithSelector(
                ReactiveAutoPay.PlanAlreadyCompleted.selector,
                id
            )
        );
        rc.resumePlan(id);
    }

    function testVaultConstructorRejectsZeroAddress() public {
        vm.expectRevert(AutoPayVault.ZeroAddress.selector);
        new AutoPayVault(IPayable(payable(address(0))), address(rc));
        vm.expectRevert(AutoPayVault.ZeroAddress.selector);
        new AutoPayVault(IPayable(SEPOLIA_PROXY), address(0));
    }

    function testVaultPaymentFailedWhenPayeeReverts() public {
        RevertingPayee bad = new RevertingPayee();
        vm.expectEmit(true, true, false, true, address(vault));
        emit AutoPayVault.PaymentFailed(1, address(bad), 0.001 ether);
        vm.prank(SEPOLIA_PROXY);
        vault.executePayment(address(rc), 1, address(bad), 0.001 ether);
        assertEq(address(vault).balance, 0.01 ether);
    }

    function testVaultPaymentFailedWhenPayeeBurnsGas() public {
        GasBurner burner = new GasBurner();
        vm.expectEmit(true, true, false, true, address(vault));
        emit AutoPayVault.PaymentFailed(1, address(burner), 0.001 ether);
        vm.prank(SEPOLIA_PROXY);
        vault.executePayment(address(rc), 1, address(burner), 0.001 ether);
        // Funds stay in the vault; the call did not run out of gas.
        assertEq(address(vault).balance, 0.01 ether);
    }

    // ---------- helpers ----------

    function _cronLog() internal view returns (IReactive.LogRecord memory) {
        return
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
            });
    }
}

/// @notice Minimal stand-in for the Reactive system contract
/// (0x8888...8888). Etched there on local chains so subscribe /
/// requestCallback / debt calls succeed instead of reverting on a
/// non-contract address. Records the last callback request for assertions.
contract MockSystem {
    uint256 public callbackCount;
    uint256 public lastChainId;
    address public lastRecipient;
    uint64 public lastGasLimit;
    bytes32 public lastPayloadHash;

    function subscribe(
        uint256,
        address,
        uint256,
        uint256,
        uint256,
        uint256
    ) external {}

    function unsubscribe(
        uint256,
        address,
        uint256,
        uint256,
        uint256,
        uint256
    ) external {}

    function requestCallback(
        ISystemContract.CallbackVersion,
        bytes memory
    ) external {}

    function requestCallbackV_1_0(
        ISystemContract.CallbackConfiguration_V_1_0 memory config_
    ) external {
        callbackCount += 1;
        lastChainId = config_.chainId;
        lastRecipient = config_.recipient;
        lastGasLimit = config_.gasLimit;
        // Hash, not the raw bytes: on a fork the real system contract's
        // storage already holds data in these slots, and a storage `bytes`
        // assignment validates the old encoding (panic 0x22). A bytes32
        // write has no such validation.
        lastPayloadHash = keccak256(config_.payload);
    }

    function debt(address) external pure returns (uint256) {
        return 0;
    }

    receive() external payable {}
}

/// @notice Payee whose receive() always reverts.
contract RevertingPayee {
    receive() external payable {
        revert("no");
    }
}

/// @notice Payee whose receive() burns far more gas than the vault forwards
/// (PAYEE_CALL_GAS_CAP). Proves a gas-burning payee cannot make
/// executePayment run out of gas: the bounded call fails and PaymentFailed
/// is emitted instead.
contract GasBurner {
    uint256 public sink;

    receive() external payable {
        uint256 s;
        for (uint256 i = 0; i < 300_000; ++i) {
            s += i;
        }
        sink = s;
    }
}
