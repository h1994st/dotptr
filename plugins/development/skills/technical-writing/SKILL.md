---
name: technical-writing
description: Use when you write or edit documentation, a README, a commit message, a PR, an issue, or a code comment. Applies the ASD-STE100 Simplified Technical English rules.
---

# Technical writing (ASD-STE100)

Write all technical text in ASD-STE100 Simplified Technical English.

## Words

- Use simple, common words. Use one word for one meaning, and use the same
  word each time. For example, do not change between "folder" and "directory".
- Use a verb for an action. Do not make a noun from a verb ("do a check of" →
  "check").
- Do not use phrasal verbs ("set up" → "install" or "configure", "find out" →
  "find").
- Technical names (commands, files, flags, APIs) are always correct as they
  are. Put them in backticks.

## Sentences

- Procedures: 20 words or fewer per sentence. Descriptions: 25 words or fewer.
- Write one instruction in one sentence. Put the instruction first.
- Use the active voice. Say who or what does the action.
- Use only simple tenses: present, past, and future.
- Use the imperative for instructions ("Run the tests.").
- Do not leave out words such as "the", "a", or "is" to make text shorter.

## Paragraphs and lists

- One paragraph has one topic. Use six sentences or fewer.
- Use a numbered list for steps in sequence. Use a bulleted list for items
  without sequence.
- Put a warning or a caution before the step that it is about.

## Examples

| Before                                                                                      | After                                                    |
| ------------------------------------------------------------------------------------------- | -------------------------------------------------------- |
| The configuration file should be updated by the user prior to the service being restarted.  | Update the configuration file. Then restart the service. |
| In order to set up the tool, you'll need to make sure Homebrew has been installed.          | Install Homebrew. Then install the tool.                 |
| This PR basically refactors the parser so that it's a lot easier to maintain going forward. | This PR moves the token logic into a separate module.    |
