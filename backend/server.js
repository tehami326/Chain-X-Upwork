const express = require("express");
const cors = require("cors");
const dotenv = require("dotenv");
const { ethers } = require("ethers");

const {
    CHAINX_TOKEN_ADDRESS,
    CHAINX_UPWORK_ADDRESS,
    CHAINX_TOKEN_ABI,
    CHAINX_UPWORK_ABI,
} = require("../shared/contractConfig");

dotenv.config();

const app = express();
app.use(cors());
app.use(express.json());


const ZERO_ADDRESS = "0x0000000000000000000000000000000000000000";

const toBigInt = (v) => {
    if (typeof v === "bigint") return v;
    if (typeof v === "number") return BigInt(v);
    if (typeof v === "string") return BigInt(v.trim());
    throw new Error("Invalid numeric value, expected string/number/bigint");
};

const safeErr = (err) => ({
    message: err?.reason || err?.shortMessage || err?.message || "Unknown error",
    code: err?.code,
    data: err?.data,
});

const requireEnv = (name) => {
    if (!process.env[name] || String(process.env[name]).trim() === "") {
        throw new Error(`Missing required env var: ${name}`);
    }
    return process.env[name].trim();
};

const RPC_URL = requireEnv("RPC_URL");
const PRIVATE_KEY = requireEnv("PRIVATE_KEY");

const provider = new ethers.JsonRpcProvider(RPC_URL);
const wallet = new ethers.Wallet(PRIVATE_KEY, provider);


const chainXUpwork = new ethers.Contract(
    CHAINX_UPWORK_ADDRESS,
    CHAINX_UPWORK_ABI,
    wallet
);


const defaultToken =
    CHAINX_TOKEN_ADDRESS && CHAINX_TOKEN_ADDRESS !== ZERO_ADDRESS
        ? new ethers.Contract(CHAINX_TOKEN_ADDRESS, CHAINX_TOKEN_ABI, wallet)
        : null;

const erc20For = (tokenAddress) =>
    new ethers.Contract(tokenAddress, CHAINX_TOKEN_ABI, wallet);

// ---------- Health / Ping ----------
app.get("/ping", (_req, res) => res.json({ ok: true, ts: Date.now() }));

// ---------- GET /jobs/count ----------
app.get("/jobs/count", async (_req, res) => {
    try {
        const count = await chainXUpwork.jobCount();
        res.json({ jobCount: count.toString() });
    } catch (error) {
        console.error("GET /jobs/count error:", error);
        res.status(500).json(safeErr(error));
    }
});

// ---------- POST /jobs (post a new job) ----------
app.post("/jobs", async (req, res) => {
    try {
        const { description, payment, deadlineTimestamp, tokenAddress } = req.body;

        if (!description || description.trim() === "") {
            return res.status(400).json({ message: "description is required" });
        }
        if (payment == null) {
            return res.status(400).json({ message: "payment is required (wei)" });
        }
        if (deadlineTimestamp == null) {
            return res.status(400).json({ message: "deadlineTimestamp is required (unix seconds)" });
        }
        if (!tokenAddress) {
            return res.status(400).json({ message: "tokenAddress is required" });
        }

        const paymentBI = toBigInt(payment);
        const deadlineBI = toBigInt(deadlineTimestamp);

        // ERC-20 payment
        if (tokenAddress !== ZERO_ADDRESS) {
            const token = erc20For(tokenAddress);
            const allowance = await token.allowance(wallet.address, CHAINX_UPWORK_ADDRESS);
            if (allowance < paymentBI) {
                const approveTx = await token.approve(CHAINX_UPWORK_ADDRESS, paymentBI);
                await approveTx.wait();
            }
            const tx = await chainXUpwork.postJob(description, paymentBI, deadlineBI, tokenAddress);
            const receipt = await tx.wait();
            return res.json({ message: "Job posted successfully (ERC-20)", transactionHash: receipt.hash });
        }

        // Native ETH payment
        const tx = await chainXUpwork.postJob(description, paymentBI, deadlineBI, ZERO_ADDRESS, { value: paymentBI });
        const receipt = await tx.wait();
        res.json({ message: "Job posted successfully (ETH)", transactionHash: receipt.hash });
    } catch (error) {
        console.error("POST /jobs error:", error);
        res.status(500).json(safeErr(error));
    }
});

// ---------- POST /jobs/:id/accept ----------
app.post("/jobs/:id/accept", async (req, res) => {
    try {
        const jobId = Number(req.params.id);
        const { expectedToken, privateKey } = req.body || {};

        if (!Number.isInteger(jobId) || jobId < 0) {
            return res.status(400).json({ message: "Invalid jobId" });
        }
        if (!expectedToken) return res.status(400).json({ message: "expectedToken is required" });
        if (!privateKey) return res.status(400).json({ message: "privateKey is required to sign" });

        const tempWallet = new ethers.Wallet(privateKey, provider);
        const upworkWithTempSigner = chainXUpwork.connect(tempWallet);

        const tx = await upworkWithTempSigner.acceptJob(jobId, expectedToken);
        const receipt = await tx.wait();

        res.json({ message: `Job ${jobId} accepted successfully`, transactionHash: receipt.hash, sender: tempWallet.address });
    } catch (error) {
        console.error(`POST /jobs/${req.params.id}/accept error:`, error);
        res.status(500).json(safeErr(error));
    }
});

// ---------- POST /jobs/:id/submit ----------
app.post("/jobs/:id/submit", async (req, res) => {
    try {
        const jobId = Number(req.params.id);
        const { submissionLink, privateKey } = req.body || {};

        if (!submissionLink || submissionLink.trim() === "") {
            return res.status(400).json({ message: "submissionLink is required" });
        }
        if (!privateKey) return res.status(400).json({ message: "privateKey is required for signing" });

        const tempWallet = new ethers.Wallet(privateKey, provider);
        const upworkWithTempSigner = chainXUpwork.connect(tempWallet);

        const tx = await upworkWithTempSigner.submitWork(jobId, submissionLink);
        const receipt = await tx.wait();

        res.json({ message: `Work submitted for job ${jobId}`, transactionHash: receipt.hash, sender: tempWallet.address });
    } catch (error) {
        console.error(`POST /jobs/${req.params.id}/submit error:`, error);
        res.status(500).json(safeErr(error));
    }
});

// ---------- POST /jobs/:id/approve ----------
app.post("/jobs/:id/approve", async (req, res) => {
    try {
        const jobId = Number(req.params.id);
        const tx = await chainXUpwork.approveWork(jobId);
        const receipt = await tx.wait();
        res.json({ message: `Work approved for job ${jobId}`, transactionHash: receipt.hash });
    } catch (error) {
        console.error(`POST /jobs/${req.params.id}/approve error:`, error);
        res.status(500).json(safeErr(error));
    }
});

// ---------- POST /jobs/:id/cancel (client) ----------
app.post("/jobs/:id/cancel", async (req, res) => {
    try {
        const jobId = Number(req.params.id);
        const tx = await chainXUpwork.cancelJob(jobId);
        const receipt = await tx.wait();
        res.json({ message: `Job ${jobId} cancelled by client`, transactionHash: receipt.hash });
    } catch (error) {
        console.error(`POST /jobs/${req.params.id}/cancel error:`, error);
        res.status(500).json(safeErr(error));
    }
});

// ---------- POST /jobs/:id/freelancer-cancel ----------
app.post("/jobs/:id/freelancer-cancel", async (req, res) => {
    try {
        const jobId = Number(req.params.id);
        const { privateKey } = req.body || {};

        if (!privateKey) {
            return res.status(400).json({ message: "privateKey is required for signing" });
        }

        const tempWallet = new ethers.Wallet(privateKey, provider);
        const upworkWithTempSigner = chainXUpwork.connect(tempWallet);

        const tx = await upworkWithTempSigner.cancelByFreelancer(jobId);
        const receipt = await tx.wait();

        res.json({
            message: `Job ${jobId} cancelled by freelancer`,
            transactionHash: receipt.hash,
            sender: tempWallet.address
        });
    } catch (error) {
        console.error(`POST /jobs/${req.params.id}/freelancer-cancel error:`, error);
        res.status(500).json(safeErr(error));
    }
});

// ---------- GET /jobs/:id/token ----------
app.get("/jobs/:id/token", async (req, res) => {
    try {
        const jobId = Number(req.params.id);
        const token = await chainXUpwork.getJobToken(jobId);
        const symbol = await chainXUpwork.getTokenSymbol(jobId);
        res.json({ tokenAddress: token, symbol });
    } catch (error) {
        console.error(`GET /jobs/${req.params.id}/token error:`, error);
        res.status(500).json(safeErr(error));
    }
});

// ---------- GET /jobs/:id ----------
app.get("/jobs/:id", async (req, res) => {
    try {
        const jobId = Number(req.params.id);
        if (!Number.isInteger(jobId) || jobId < 0) {
            return res.status(400).json({ message: "Invalid jobId" });
        }

        const job = await chainXUpwork.jobs(jobId);
        res.json({
            jobId,
            client: job.client,
            freelancer: job.freelancer,
            description: job.description,
            payment: job.payment?.toString?.(),
            deadline: job.deadline?.toString?.(),
            tokenAddress: job.token,
            isActive: job.isActive,
            isCompleted: job.isCompleted,
            submissionLink: job.submissionLink
        });
    } catch (error) {
        console.error(`GET /jobs/${req.params.id} error:`, error);
        res.status(500).json(safeErr(error));
    }
});

// ---------- Start server ----------
const PORT = process.env.PORT ? Number(process.env.PORT) : 4000;
app.listen(PORT, "0.0.0.0", () => {
    console.log(`Backend server running on http://0.0.0.0:${PORT}`);
    console.log(`Wallet: ${wallet.address}`);
});
