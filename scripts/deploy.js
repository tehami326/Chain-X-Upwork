const hre = require("hardhat");

async function main() {
    const ChainXUpwork = await hre.ethers.getContractFactory("ChainXUpwork");

    const chainXUpwork = await ChainXUpwork.deploy();
    await chainXUpwork.waitForDeployment();

    console.log("ChainXUpwork deployed to:", chainXUpwork.target);
}

main()
    .then(() => process.exit(0))
    .catch((error) => {
        console.error(error);
        process.exit(1);
    });
