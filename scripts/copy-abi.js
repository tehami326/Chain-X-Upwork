const fs = require("fs");
const path = require("path");

async function main() {
    const artifactPath = path.join(
        __dirname,
        "../artifacts/contracts/ChainXUpwork.sol/ChainXUpwork.json"
    );

    const abiDir = path.join(__dirname, "../frontend/src/abi");
    if (!fs.existsSync(abiDir)) {
        fs.mkdirSync(abiDir, { recursive: true });
    }

    const artifact = JSON.parse(fs.readFileSync(artifactPath, "utf8"));

    fs.writeFileSync(
        path.join(abiDir, "ChainXUpwork.json"),
        JSON.stringify(artifact, null, 2)
    );

    console.log("ABI copied to frontend/src/abi/ChainXUpwork.json");
}

main().catch((error) => {
    console.error(error);
    process.exitCode = 1;
});
