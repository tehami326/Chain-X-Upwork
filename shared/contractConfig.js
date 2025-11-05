const ChainXTokenArtifact = require("../artifacts/contracts/ChainXToken.sol/ChainXToken.json");
const ChainXUpworkArtifact = require("../artifacts/contracts/ChainXUpwork.sol/ChainXUpwork.json");


const CHAINX_TOKEN_ADDRESS = "0x5FbDB2315678afecb367f032d93F642f64180aa3";
const CHAINX_UPWORK_ADDRESS = "0xe7f1725E7734CE288F8367e1Bb143E90bb3F0512";

const CHAINX_TOKEN_ABI = ChainXTokenArtifact.abi;
const CHAINX_UPWORK_ABI = ChainXUpworkArtifact.abi;

module.exports = {
    CHAINX_TOKEN_ADDRESS,
    CHAINX_UPWORK_ADDRESS,
    CHAINX_TOKEN_ABI,
    CHAINX_UPWORK_ABI
};
