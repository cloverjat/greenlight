# Greenlight

Stablecoin payouts for creator campaigns on QDay Aevum Testnet. Built for Aevum Builder Challenge #1.

## The problem
Contests can draw thousands of entries. Checking each one is slow, and creators wait to be paid.

## How it works
1. A project sets the rules and locks the prize pool in tUSD8.
2. Creators submit one post each.
3. An AI checker marks each entry pass or reject, with a reason.
4. Rejected creators can appeal.
5. The project (or, in managed campaigns, our moderators) approves winners and pays them in one transaction.
6. If nobody approves by the deadline, unpaid passed entries can claim an equal split of what is left.

## Pricing
| | Self-serve | Managed |
|---|---|---|
| Commission on prizes paid | 0% | 15% |
| Screening fee | per 500 entries | per 500 entries |

## Trust and limits
- No function lets the platform withdraw a prize pool.
- The AI checker cannot move money, but its verdict decides who is eligible, including for the deadline split.
- In managed campaigns, platform moderators choose who is paid from passed or appealed entries.
- The platform can add or remove moderators.
- One entry per wallet does not stop one person using several wallets.
- Testnet only. Not audited.

## Status
Contract and tests are done. Web app, AI checker and deployment are in progress.

## Test
    forge test
