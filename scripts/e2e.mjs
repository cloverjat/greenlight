// Local end-to-end test of the AI checker against anvil, with X and Gemini stubbed.
import { ethers } from "ethers";
import fs from "fs";
const RPC = "http://127.0.0.1:8545";
const art = (f, n) => JSON.parse(fs.readFileSync(`out/${f}/${n}.json`));
const p = new ethers.JsonRpcProvider(RPC, undefined, { cacheTimeout: -1 });
const [brand, platform, checkerS, creator] = await Promise.all([0, 1, 2, 3].map((i) => p.getSigner(i)));
const key = ethers.HDNodeWallet.fromPhrase("test test test test test test test test test test test junk", undefined, "m/44'/60'/0'/0/2").privateKey;
const deploy = async (a, s, ...args) => { const c = await new ethers.ContractFactory(a.abi, a.bytecode.object, s).deploy(...args); await c.waitForDeployment(); return c; };
const usd = await deploy(art("Greenlight.t.sol", "MockUSD"), brand);
const g = await deploy(art("Greenlight.sol", "Greenlight"), brand, usd.target, platform.address, checkerS.address, 10_000_000);
await (await usd.mint(brand.address, 1_000_000_000)).wait();
await (await usd.approve(g.target, ethers.MaxUint256)).wait();
const now = (await p.getBlock("latest")).timestamp;
await (await g.createCampaign(100_000_000, now + 3600, now + 7200, false, 500, "Mention Greenlight")).wait();
await (await g.connect(creator).submit(1, "https://x.com/someone/status/123")).wait();

Object.assign(process.env, { CHECKER_KEY: key, GEMINI_API_KEY: "stub", CONTRACT: g.target, RPC_URL: RPC });
const { default: screen, ownerCode } = await import("../netlify/functions/screen.js");
const real = globalThis.fetch;
globalThis.fetch = async (u, o) => {
  if (String(u).includes("oembed")) return Response.json({ html: `<blockquote><p lang="en">I love Greenlight ${ownerCode(creator.address)}</p></blockquote>` });
  if (String(u).includes("generativelanguage")) return Response.json({ candidates: [{ content: { parts: [{ text: '{"passed":true,"reason":"Mentions Greenlight"}' }] } }] });
  return real(u, o);
};
const res = await screen(new Request("http://x/api/screen", { method: "POST", body: JSON.stringify({ id: 1, creator: creator.address }) }));
console.log(res.status, await res.text());
console.log("status on chain:", (await g.entries(1, creator.address)).status);
