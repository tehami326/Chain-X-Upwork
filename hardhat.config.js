/** @type import('hardhat/config').HardhatUserConfig */
require("@nomicfoundation/hardhat-toolbox");
require("dotenv").config();

const { PRIVATE_KEY, LOCAL_RPC_URL, SEPOLIA_RPC_URL } = process.env;

module.exports = {
  solidity: "0.8.20",
  networks: {
    hardhat: {},

    // Localhost (Hardhat node)
    localhost: {
      url: LOCAL_RPC_URL || "http://127.0.0.1:8545",
      // no accounts needed, Hardhat node provides 20 unlocked accounts automatically
    },

    // Sepolia Testnet
    sepolia: {
      url: SEPOLIA_RPC_URL || "",
      accounts: PRIVATE_KEY ? [PRIVATE_KEY] : [],
    },
  },
};
