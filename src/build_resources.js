const fs = require("fs");

const PACKAGE_URL =
  "https://data.ibb.gov.tr/api/3/action/package_show?id=hourly-public-transport-data-set";

const MONTHS = {
  "Ocak": "01", "Şubat": "02", "Mart": "03", "Nisan": "04",
  "Mayıs": "05", "Haziran": "06", "Temmuz": "07", "Ağustos": "08",
  "Eylül": "09", "Ekim": "10", "Kasım": "11", "Aralık": "12",
};

async function main() {
  const response = await fetch(PACKAGE_URL);
  const json = await response.json();

  const resources = {};
  for (const resource of json.result.resources) {
    const parts = resource.name.normalize("NFC").split(" ");
    const monthNumber = MONTHS[parts[0]];
    const year = parts[1];
    if (!monthNumber) {
      console.log("Skipped:", resource.name);
      continue;
    }
    resources[year + "-" + monthNumber] = resource.id;
  }

  fs.mkdirSync("config", { recursive: true });
  fs.writeFileSync("config/resources.json", JSON.stringify(resources, null, 2));
  console.log("Saved", Object.keys(resources).length, "months to config/resources.json");
}

main();