require("dotenv").config();
const { ethers } = require("ethers");

console.log("PRIVATE_KEY:", process.env.PRIVATE_KEY);

try {
    const wallet = new ethers.Wallet(process.env.PRIVATE_KEY);
    console.log("Wallet address:", wallet.address);
} catch (error) {
    console.error("Wallet creation error:", error.message);
}
