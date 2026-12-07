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

On testnet the screening fee is deployed as 1 tUSD8 per 500 entries, because faucet amounts are small. The planned real price is 10.

## Entry ownership
Each post must contain the code `GL-` plus the last six characters of the creator's wallet, so people cannot submit someone else's post.

## Layout
- `src/` contract, `test/` Foundry tests
- `web/` static page
- `netlify/functions/screen.js` AI checker (reads the post with X oEmbed, judges with Gemini)

The checker needs `CHECKER_KEY`, `GEMINI_API_KEY` and `CONTRACT` as environment variables.
Long posts may be cut off by oEmbed, and images and video are not checked.

## Status
Contract, web page and checker are written. Not yet deployed.

## Test
    forge test
    npm i && forge build && anvil &   then   node scripts/e2e.mjs
