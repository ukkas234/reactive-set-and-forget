// SPDX-License-Identifier: MIT
pragma solidity ^0.8.29;

import { IPayable } from "@reactive/src/interfaces/IPayable.sol";
import { AbstractCallback } from "@reactive/src/base/AbstractCallback.sol";

/// @title AutoPayVault — destination-side vault that pays recurring plans.
/// @notice Receives callbacks from ReactiveAutoPay (via the Sepolia callback
/// proxy) and pays ETH to the plan payee. The vault holds the funds, so it
/// must be funded before plans can pay out. If the balance is too low the
/// payment is skipped (event emitted) instead of reverting: a reverting
/// callback is still billed in full by the proxy.
///
/// @dev Security notes:
/// - executePayment is guarded twice, as the docs require: onlyServiceProvider
///   (caller must be the callback proxy) and onlyCallbackSender (the injected
///   sender address must be the authorized ReactiveAutoPay). Either check
///   alone would be bypassable.
/// - The ETH transfer to the payee is the last state-changing step and no
///   accounting state exists after it, so a reentrant payee cannot corrupt
///   anything; it also cannot re-enter executePayment, which requires the
///   proxy as msg.sender.
/// - Only the owner (deployer) can withdraw leftover funds.
contract AutoPayVault is AbstractCallback {
    /// @notice Max gas forwarded to the payee's receive/fallback.
    /// A payee that burns gas can never consume more than this.
    uint256 public constant PAYEE_CALL_GAS_CAP = 100_000;

    /// @notice Gas kept in reserve for the PaymentFailed emit and return,
    /// so a gas-burning payee can never make this function run out of gas.
    uint256 public constant GAS_RESERVE = 50_000;

    address public owner;

    event PaymentExecuted(uint256 indexed planId, address indexed payee, uint256 amount);
    event PaymentSkipped(uint256 indexed planId, address indexed payee, uint256 amount);
    event PaymentFailed(uint256 indexed planId, address indexed payee, uint256 amount);
    event Withdrawn(address indexed to, uint256 amount);

    error NotOwner(address caller);
    error ZeroAddress();

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner(msg.sender);
        _;
    }

    /// @param callbackProxy_ Callback proxy on this chain (Sepolia).
    /// @param callbackSender_ ReactiveAutoPay address authorized to trigger
    /// payments. Immutable: getting it wrong means redeploying.
    constructor(
        IPayable callbackProxy_,
        address callbackSender_
    ) payable AbstractCallback(callbackProxy_, callbackSender_) {
        if (address(callbackProxy_) == address(0) || callbackSender_ == address(0)) {
            revert ZeroAddress();
        }
        owner = msg.sender;
    }

    /// @notice Pay one scheduled installment to the payee. Called by the
    /// callback proxy on behalf of the authorized reactive contract.
    /// @dev Never reverts for business reasons (underfunded vault or a
    /// failing payee): the proxy bills a failed callback in full, so a skip
    /// is cheaper and leaves the funds in the vault for a later retry.
    function executePayment(
        address reactive_,
        uint256 planId_,
        address payee_,
        uint256 amount_
    ) external onlyServiceProvider onlyCallbackSender(reactive_) {
        if (address(this).balance < amount_) {
            emit PaymentSkipped(planId_, payee_, amount_);
            return;
        }
        // Forward bounded gas to the payee and keep a reserve for the
        // PaymentFailed emit below: an unbounded `call` would let a
        // gas-burning payee consume everything and make this function
        // itself run out of gas (a failed callback is still billed in full).
        uint256 fwdGas = 0;
        if (gasleft() > GAS_RESERVE) {
            uint256 available = gasleft() - GAS_RESERVE;
            fwdGas = available > PAYEE_CALL_GAS_CAP
                ? PAYEE_CALL_GAS_CAP
                : available;
        }
        (bool ok, ) = payee_.call{ value: amount_, gas: fwdGas }("");
        if (!ok) {
            emit PaymentFailed(planId_, payee_, amount_);
            return;
        }
        emit PaymentExecuted(planId_, payee_, amount_);
    }

    /// @notice Settles outstanding debt from this contract's own balance.
    function coverDebt() external {
        _coverDebt();
    }

    /// @notice Owner withdraws funds (e.g. leftover demo funds).
    function withdraw(uint256 amount_) external onlyOwner {
        (bool ok, ) = payable(owner).call{ value: amount_ }("");
        if (!ok) revert TransferFailed();
        emit Withdrawn(owner, amount_);
    }
}
