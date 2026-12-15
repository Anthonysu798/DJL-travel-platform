import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";

const config = JSON.parse(readFileSync(resolve(__dirname, "../../components.json"), "utf8"));
const pkg = JSON.parse(readFileSync(resolve(__dirname, "../../package.json"), "utf8"));

describe("shadcn components.json", () => {
  it("generates components with Hugeicons, the icon set the app ships", () => {
    expect(config.iconLibrary).toBe("hugeicons");
    expect(pkg.dependencies).toHaveProperty("@hugeicons/react");
    expect(pkg.dependencies).toHaveProperty("@hugeicons/core-free-icons");
    expect(pkg.dependencies).not.toHaveProperty("lucide-react");
  });
});
