const { ethers } = require("hardhat");

async function main() {
    const [deployer] = await ethers.getSigners();
    console.log("Deploying ChainXToken with account:", deployer.address);

    const initialSupply = ethers.parseUnits("1000", 18);

    const ChainXToken = await ethers.getContractFactory("ChainXToken");
    const token = await ChainXToken.deploy(initialSupply);


    if (typeof token.waitForDeployment === "function") {
        await token.waitForDeployment();
    } else {
        await token.deployed();
    }

    const tokenAddress = token.target ?? token.address;
    console.log("✅ ChainXToken deployed to:", tokenAddress);
    console.log(`TOKEN_ADDRESS=${tokenAddress}`);
}

main().catch((error) => {
    console.error(error);
    process.exit(1);
});
