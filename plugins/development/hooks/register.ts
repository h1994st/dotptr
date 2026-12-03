// Adds the short conventions to the system prompt of each session.
//
// The text comes from skills/repo-init/rules.md, the one source that the
// repo-init skill also writes into AGENTS.md. When the project AGENTS.md
// already has that block, the section is skipped, so the text is not sent two
// times.

import type { Register } from "claude-code";

const SECTION_ID = "development:conventions";
const RULES_PATH = "skills/repo-init/rules.md";
const MARKER = "<!-- dotptr:conventions -->";

export const register: Register = (on) => {
  on("prompt.compose", async ($, e, next) => {
    const composed = await next(e);

    const root = (await $.session.repo())?.root ?? (await $.session.cwd());
    const agents = await $.fs.read(`${root}/AGENTS.md`).catch(() => "");
    if (typeof agents === "string" && agents.includes(MARKER)) return composed;

    const rules = await $.fs
      .read(`${$.plugin.root}/${RULES_PATH}`)
      .catch(() => undefined);
    if (typeof rules !== "string" || rules.trim() === "") return composed;

    return {
      ...composed,
      sections: [
        ...composed.sections,
        { id: SECTION_ID, text: rules.trim(), scope: "session" },
      ],
    };
  }).catch(($, e, next) => next(e));
};
