import { expect, test } from "claude-code/testing";
import type { TestBody } from "claude-code/testing";

const ROOT = "/repo";
const BASE = [{ id: "intro", text: "base", scope: "shared" }] as const;
const RULES = "## Conventions\n\n- Commits use Conventional Commits.\n";
const MARKER = "<!-- dotptr:conventions -->";

const INPUT = {
  model: "claude-opus-5-5",
  promptModel: "claude-opus-5-5",
  surfaces: ["terminal"],
  tools: [],
  outputStyle: null,
  traits: [],
} as const;

type Files = Record<string, string>;

/** Stand in for the engine: a base prompt, a repository at ROOT, and files. */
const engine = (on: Parameters<TestBody>[1], files: Files) => {
  on("prompt.compose", () => ({ sections: BASE }));
  on("session.cwd", () => ({ value: ROOT }));
  on("session.repo", () => ({
    value: { root: ROOT, remote: null, internal: false, name: null },
  }));
  on("fs.exists", (_, e) => ({
    value: Object.keys(files).some((name) => e.path.endsWith(name)),
  }));
  on("fs.read", (_, e) => {
    const found = Object.entries(files).find(([name]) => e.path.endsWith(name));
    return found === undefined
      ? { deny: `ENOENT: ${e.path}` }
      : { value: found[1] };
  });
};

test("adds the conventions section", async ($, on) => {
  engine(on, { "/skills/repo-init/rules.md": RULES });

  const { sections } = await $.prompt.compose(INPUT);

  expect(sections[0]?.id).toBe("intro");
  expect(sections.at(-1)).toMatchObject({
    id: "development:conventions",
    scope: "session",
  });
  expect(sections.at(-1)?.text).toContain("Conventional Commits");
});

test("skips when AGENTS.md has the block", async ($, on) => {
  engine(on, {
    "/skills/repo-init/rules.md": RULES,
    [`${ROOT}/AGENTS.md`]: `# Repo\n\n${MARKER}\n\nrules\n`,
  });

  const { sections } = await $.prompt.compose(INPUT);

  expect(sections.map((s) => s.id)).toEqual(["intro"]);
});

test("adds the section when AGENTS.md has no block", async ($, on) => {
  engine(on, {
    "/skills/repo-init/rules.md": RULES,
    [`${ROOT}/AGENTS.md`]: "# Repo\n\nOther notes.\n",
  });

  const { sections } = await $.prompt.compose(INPUT);

  expect(sections.map((s) => s.id)).toEqual([
    "intro",
    "development:conventions",
  ]);
});

test("adds nothing when rules.md cannot be read", async ($, on) => {
  engine(on, {});

  const { sections } = await $.prompt.compose(INPUT);

  expect(sections.map((s) => s.id)).toEqual(["intro"]);
});
