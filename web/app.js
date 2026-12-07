import { ethers } from "https://cdn.jsdelivr.net/npm/ethers@6.13.4/dist/ethers.min.js";
const cfg = await (await fetch("config.json")).json();
const $ = (id) => document.getElementById(id);
const ABI = [
  "function createCampaign(uint256,uint64,uint64,bool,uint256,string) returns (uint256)",
  "function screeningFee(uint256) view returns (uint256)",
  "function submit(uint256,string)", "function appeal(uint256,string)",
  "function approve(uint256,address[],uint256[])", "function claim(uint256)", "function refund(uint256)",
  "function campaigns(uint256) view returns (address brand,uint64 submitBy,uint64 decideBy,uint256 pool,uint256 feeReserve,uint256 passedUnpaid,uint256 share,uint256 feeBps,bool managed,uint256 maxEntries,uint256 entryCount,string rules)",
  "function entries(uint256,address) view returns (uint8 status,string postUrl,string note)",
  "event CampaignCreated(uint256 indexed id,address indexed brand,uint256 pool,uint64 submitBy,uint64 decideBy,string rules)",
  "event Submitted(uint256 indexed id,address indexed creator,string postUrl)",
];
const TOKEN = ["function approve(address,uint256) returns (bool)"];
const STATUS = ["None", "Waiting for AI", "AI passed", "AI rejected", "Appealed", "Paid"];
const read = new ethers.Contract(cfg.contract || ethers.ZeroAddress, ABI, new ethers.JsonRpcProvider(cfg.rpc));
let signer, me;

const say = (t) => { $("msg").hidden = false; $("msg").textContent = t; };
const el = (tag, text, cls) => { const e = document.createElement(tag); if (text) e.textContent = text; if (cls) e.className = cls; return e; };
const usd = (v) => ethers.formatUnits(v, 6);
const run = (fn) => async () => { try { await fn(); } catch (e) { console.error(e); say(e.reason || e.shortMessage || e.message); } };
const button = (text, fn) => { const b = el("button", text); b.onclick = run(fn); return b; };

async function connect() {
  if (!window.ethereum) throw new Error("Install a wallet such as MetaMask");
  const chainId = "0x" + cfg.chainId.toString(16);
  await ethereum.request({ method: "eth_requestAccounts" });
  try { await ethereum.request({ method: "wallet_switchEthereumChain", params: [{ chainId }] }); }
  catch { await ethereum.request({ method: "wallet_addEthereumChain", params: [{ chainId, chainName: "QDay Aevum Testnet", rpcUrls: [cfg.rpc], blockExplorerUrls: [cfg.explorer], nativeCurrency: { name: "tQDAY", symbol: "tQDAY", decimals: 18 } }] }); }
  signer = await new ethers.BrowserProvider(ethereum).getSigner();
  me = await signer.getAddress();
  $("me").textContent = me;
}
async function send(method, ...args) {
  if (!cfg.contract) throw new Error("Contract is not deployed yet");
  if (!signer) await connect();
  say("Confirm in your wallet…");
  const tx = await read.connect(signer)[method](...args, { type: 0 });
  say("Waiting for the network…");
  const receipt = await tx.wait();
  say("Done.");
  return receipt;
}
async function showCost() {
  const pool = Number($("pool").value || 0), fee = $("managed").checked ? pool * 0.15 : 0;
  const screening = cfg.contract ? usd(await read.screeningFee(BigInt($("max").value || 1))) : String(10 * Math.ceil(($("max").value || 1) / 500));
  $("cost").textContent = `You pay ${pool} prize + ${screening} screening + up to ${fee.toFixed(2)} management, in tUSD8.`;
}
async function create() {
  if (!cfg.contract) throw new Error("Contract is not deployed yet");
  if (!signer) await connect();
  const pool = ethers.parseUnits($("pool").value, 6), max = BigInt($("max").value), managed = $("managed").checked;
  const total = pool + (managed ? pool * 15n / 100n : 0n) + await read.screeningFee(max);
  say("Approve the tUSD8 amount in your wallet…");
  await (await new ethers.Contract(cfg.token, TOKEN, signer).approve(cfg.contract, total, { type: 0 })).wait();
  const now = Math.floor(Date.now() / 1000);
  const submitBy = now + Math.round(Number($("sub").value) * 3600);
  const receipt = await send("createCampaign", pool, submitBy, submitBy + Math.round(Number($("dec").value) * 3600), managed, max, $("rules").value);
  const log = receipt.logs.map((l) => read.interface.parseLog(l)).find((l) => l?.name === "CampaignCreated");
  $("cid").value = log.args.id.toString();
  await load();
}
async function screen(id, creator) {
  say("Reading the post and checking it…");
  const r = await fetch("/api/screen", { method: "POST", body: JSON.stringify({ id, creator }) });
  const body = await r.json();
  if (!r.ok) throw new Error(body.error);
  say((body.passed ? "Passed: " : "Rejected: ") + body.reason);
  await load();
}
async function load() {
  if (!cfg.contract) throw new Error("Contract is not deployed yet");
  const id = $("cid").value, c = await read.campaigns(id), v = $("view");
  v.replaceChildren();
  if (c.brand === ethers.ZeroAddress) return say("No campaign with that number");
  const date = (t) => new Date(Number(t) * 1000).toLocaleString();
  v.append(el("p", c.rules), el("p", `Prize left: ${usd(c.pool)} tUSD8 · ${c.entryCount}/${c.maxEntries} entries`, "mute"),
    el("p", `Entries close ${date(c.submitBy)} · Winners due ${date(c.decideBy)}`, "mute"),
    el("p", c.managed ? "Moderated by the Greenlight team. The project can also approve." : "Winners are picked by the project.", "mute"));

  if (me) v.append(el("p", `To enter, include this code in your X post: GL-${me.slice(-6).toLowerCase()}`));
  else v.append(el("p", "Connect your wallet to get your entry code.", "mute"));
  const url = el("input"); url.placeholder = "Link to your X post";
  v.append(url, button("Submit entry", async () => { await send("submit", id, url.value.trim()); await screen(id, me); }));

  const logs = await read.queryFilter(read.filters.Submitted(id), cfg.deployBlock);
  const picks = [];
  for (const log of logs) {
    const who = log.args.creator, e = await read.entries(id, who), box = el("div", "", "entry");
    const link = el("a", e.postUrl); if (/^https:\/\//.test(e.postUrl)) link.href = e.postUrl; link.target = "_blank"; link.rel = "noopener";
    box.append(el("div", `${STATUS[Number(e.status)]} · ${who}`, "mute"), link);
    if (e.note) box.append(el("div", e.note, "mute"));
    if (e.status === 1n) box.append(button("Run AI check", () => screen(id, who)));
    if (e.status === 3n && me === who) {
      const note = el("input"); note.placeholder = "Why should this count?";
      box.append(note, button("Appeal", async () => { await send("appeal", id, note.value); await load(); }));
    }
    if (e.status === 2n || e.status === 4n) {
      const amt = el("input"); amt.type = "number"; amt.placeholder = "Prize for this entry (tUSD8)";
      box.append(amt); picks.push([who, amt]);
    }
    v.append(box);
  }
  if (picks.length) v.append(button("Approve and pay winners", async () => {
    const chosen = picks.filter(([, a]) => Number(a.value) > 0);
    if (!chosen.length) throw new Error("Enter a prize for at least one entry");
    await send("approve", id, chosen.map(([w]) => w), chosen.map(([, a]) => ethers.parseUnits(a.value, 6))); await load();
  }));
  if (Date.now() / 1000 > Number(c.decideBy)) v.append(
    button("Claim my split", async () => { await send("claim", id); await load(); }), " ",
    button("Refund leftovers (project)", async () => { await send("refund", id); await load(); }));
}
$("connect").onclick = run(async () => { await connect(); if ($("cid").value) await load(); });
$("create").onclick = run(create);
$("load").onclick = run(load);
for (const i of ["pool", "max", "managed"]) $(i).oninput = run(showCost);
run(showCost)();
