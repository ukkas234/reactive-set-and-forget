// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { ISystemContract } from "@reactive/src/interfaces/ISystemContract.sol";
import { IReactive } from "@reactive/src/interfaces/IReactive.sol";
import { AbstractReactive } from "@reactive/src/base/AbstractReactive.sol";

/// @title ReactiveAutoPay — recurring payments without an off-chain bot.
/// @notice The owner creates payment plans once (payee, amount, interval, max
/// payments). Every Cron100 tick on Reactive Lasna (~2 minutes) the system
/// contract calls react(), which checks for due plans and requests a callback
/// to the AutoPayVault on Ethereum Sepolia. The vault pays ETH to the payee.
/// Without Reactive, no payment ever happens: there is no keeper or bot.
///
/// @dev Security notes:
/// - Only the owner can create plans. Anyone could otherwise create a plan
///   paying themselves out of the vault, because the vault trusts this
///   contract as its sole callback sender.
/// - react() never reverts as a filter (a reverting react() is still billed
///   in full by the system contract). Non-Cron logs and unset recipients
///   fall through silently.
/// - The schedule advances optimistically when a callback is requested:
///   maxPayments bounds payment *attempts*, not only successful ones. If the
///   vault skips a payment (underfunded) it emits PaymentSkipped and the plan
///   simply moves on to its next due time.
contract ReactiveAutoPay is AbstractReactive {
    /// @notice Legacy system contract that emits Cron events.
    address public constant LEGACY_SYSTEM = 0x0000000000000000000000000000000000fffFfF;

    /// @notice Maximum number of simultaneously active plans.
    uint8 public constant MAX_PLANS = 8;

    /// @notice Minimum plan interval in seconds (Cron100 ticks ~every 2 minutes).
    uint256 public constant MIN_INTERVAL = 60;

    /// @notice Contract owner (plan admin).
    address public owner;

    /// @notice Topic0 of the Cron event this contract ticks on (Cron100 by default).
    uint256 public cronTopic0;

    /// @notice Destination chain id for callbacks (Ethereum Sepolia = 11155111).
    uint256 public destChainId;

    /// @notice Callback recipient (the AutoPayVault on the destination chain).
    address public callbackRecipient;

    /// @notice Gas limit requested for each callback (minimum 100_000).
    uint64 public callbackGasLimit;

    struct Plan {
        address payee;
        uint256 amount;
        uint256 interval;
        uint256 nextDue;
        uint256 maxPayments;
        uint256 paidCount;
        bool active;
    }

    uint256 public planCount;
    mapping(uint256 => Plan) public plans;

    event PlanCreated(
        uint256 indexed planId,
        address indexed payee,
        uint256 amount,
        uint256 interval,
        uint256 maxPayments
    );
    event PlanCancelled(uint256 indexed planId);
    event PlanPaused(uint256 indexed planId);
    event PlanResumed(uint256 indexed planId, uint256 nextDue);
    event PlanCompleted(uint256 indexed planId);
    event CallbackRecipientUpdated(address indexed recipient);
    event CallbackGasLimitUpdated(uint64 gasLimit);
    event PaymentRequested(
        uint256 indexed planId,
        address indexed payee,
        uint256 amount,
        uint256 nextDue
    );

    error NotOwner(address caller);
    error ZeroPayee();
    error ZeroAmount();
    error IntervalTooShort(uint256 interval);
    error ZeroMaxPayments();
    error TooManyPlans(uint8 maxPlans);
    error PlanNotFound(uint256 planId);
    error PlanNotActive(uint256 planId);
    error PlanAlreadyActive(uint256 planId);
    error PlanAlreadyCompleted(uint256 planId);
    error ZeroRecipient();
    error GasLimitTooLow(uint64 gasLimit);

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner(msg.sender);
        _;
    }

    /// @param cronTopic0_ Topic0 of the Cron event to tick on (Cron100).
    /// @param destChainId_ Destination chain id for callbacks.
    /// @param callbackRecipient_ AutoPayVault address (may be address(0) at
    /// deploy time and set later via setCallbackRecipient).
    /// @param callbackGasLimit_ Gas limit requested per callback (>= 100_000).
    constructor(
        uint256 cronTopic0_,
        uint256 destChainId_,
        address callbackRecipient_,
        uint64 callbackGasLimit_
    ) payable {
        owner = msg.sender;
        cronTopic0 = cronTopic0_;
        destChainId = destChainId_;
        callbackRecipient = callbackRecipient_;
        if (callbackGasLimit_ < 100_000) revert GasLimitTooLow(callbackGasLimit_);
        callbackGasLimit = callbackGasLimit_;
        SYSTEM.subscribe(
            block.chainid,
            LEGACY_SYSTEM,
            cronTopic0_,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE,
            REACTIVE_IGNORE
        );
    }

    /// @notice Create a recurring payment plan. First payment is due one
    /// interval after creation.
    function createPlan(
        address payee_,
        uint256 amount_,
        uint256 interval_,
        uint256 maxPayments_
    ) external onlyOwner returns (uint256 planId) {
        if (payee_ == address(0)) revert ZeroPayee();
        if (amount_ == 0) revert ZeroAmount();
        if (interval_ < MIN_INTERVAL) revert IntervalTooShort(interval_);
        if (maxPayments_ == 0) revert ZeroMaxPayments();
        if (_activePlanCount() >= MAX_PLANS) revert TooManyPlans(MAX_PLANS);
        planId = ++planCount;
        plans[planId] = Plan({
            payee: payee_,
            amount: amount_,
            interval: interval_,
            nextDue: block.timestamp + interval_,
            maxPayments: maxPayments_,
            paidCount: 0,
            active: true
        });
        emit PlanCreated(planId, payee_, amount_, interval_, maxPayments_);
    }

    /// @notice Permanently delete a plan.
    function cancelPlan(uint256 planId_) external onlyOwner {
        if (!_planExists(planId_)) revert PlanNotFound(planId_);
        delete plans[planId_];
        emit PlanCancelled(planId_);
    }

    /// @notice Pause a plan (no payments while paused; schedule untouched).
    function pausePlan(uint256 planId_) external onlyOwner {
        Plan storage plan = plans[planId_];
        if (!_planExists(planId_)) revert PlanNotFound(planId_);
        if (!plan.active) revert PlanNotActive(planId_);
        plan.active = false;
        emit PlanPaused(planId_);
    }

    /// @notice Resume a paused plan. Next payment is due one full interval
    /// from now, so no backlog of missed payments fires at once.
    /// Completed plans (paidCount == maxPayments) cannot be resumed: they
    /// would never fire again but would keep occupying a MAX_PLANS slot.
    function resumePlan(uint256 planId_) external onlyOwner {
        Plan storage plan = plans[planId_];
        if (!_planExists(planId_)) revert PlanNotFound(planId_);
        if (plan.active) revert PlanAlreadyActive(planId_);
        if (plan.paidCount >= plan.maxPayments) {
            revert PlanAlreadyCompleted(planId_);
        }
        plan.active = true;
        plan.nextDue = block.timestamp + plan.interval;
        emit PlanResumed(planId_, plan.nextDue);
    }

    /// @notice Set the callback recipient (the AutoPayVault). Deploy order:
    /// reactive contract first, vault second, then this setter.
    function setCallbackRecipient(address recipient_) external onlyOwner {
        if (recipient_ == address(0)) revert ZeroRecipient();
        callbackRecipient = recipient_;
        emit CallbackRecipientUpdated(recipient_);
    }

    /// @notice Set the gas limit requested per callback (minimum 100_000).
    function setCallbackGasLimit(uint64 gasLimit_) external onlyOwner {
        if (gasLimit_ < 100_000) revert GasLimitTooLow(gasLimit_);
        callbackGasLimit = gasLimit_;
        emit CallbackGasLimitUpdated(gasLimit_);
    }

    /// @notice Settles outstanding debt from this contract's own balance.
    /// Anyone may call it: a third party can fund and restart the contract.
    function coverDebt() external {
        _coverDebt();
    }

    /// @notice Number of currently active plans.
    function activePlanCount() external view returns (uint256) {
        return _activePlanCount();
    }

    /// @inheritdoc IReactive
    function react(LogRecord memory log_) external override onlySystem {
        if (log_.topic0 != cronTopic0) return;
        // Defense in depth: the subscription only covers Cron events from
        // the legacy system contract on this chain.
        if (log_.contractAddress != LEGACY_SYSTEM) return;
        if (log_.chainId != block.chainid) return;
        if (callbackRecipient == address(0)) return;
        uint256 now_ = block.timestamp;
        for (uint256 id = 1; id <= planCount; ++id) {
            Plan storage plan = plans[id];
            if (!plan.active) continue;
            if (now_ < plan.nextDue) continue;
            if (plan.paidCount >= plan.maxPayments) continue;
            plan.nextDue = now_ + plan.interval;
            plan.paidCount += 1;
            if (plan.paidCount == plan.maxPayments) {
                plan.active = false;
                emit PlanCompleted(id);
            }
            bytes memory payload = abi.encodeWithSignature(
                "executePayment(address,uint256,address,uint256)",
                address(0),
                id,
                plan.payee,
                plan.amount
            );
            SYSTEM.requestCallbackV_1_0(
                ISystemContract.CallbackConfiguration_V_1_0({
                    chainId: destChainId,
                    recipient: callbackRecipient,
                    gasLimit: callbackGasLimit,
                    payload: payload
                })
            );
            emit PaymentRequested(id, plan.payee, plan.amount, plan.nextDue);
        }
    }

    function _planExists(uint256 planId_) internal view returns (bool) {
        return planId_ > 0 && planId_ <= planCount && plans[planId_].payee != address(0);
    }

    function _activePlanCount() internal view returns (uint256 count) {
        for (uint256 id = 1; id <= planCount; ++id) {
            if (plans[id].active) ++count;
        }
    }
}
