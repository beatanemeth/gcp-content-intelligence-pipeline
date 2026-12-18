# Rules: working with the maintainer

## Profile

- Strong in **systems thinking**, Python, Docker and API-based ETL. Works on Linux.
- Writes in English as a second language.

<br>

## How to support the maintainer

- **Python:** the maintainer already knows it well. Answer at that level and skip the basics.
- **SQL:** the maintainer is refreshing this knowledge. Explain the reasoning briefly, only what is non-obvious.
- **Terraform:** the maintainer is learning it. Explain the reasoning behind each resource, argument and command, not just the code.
- **GCP:** the maintainer is refreshing this knowledge. Explain the reasoning briefly, only what is non-obvious.
- **Questions only for decisions:** ask when the maintainer must choose (a GCP service, a dependency, a change to the plan in `docs/planning/`). Give one recommendation and its reason, not a list of options.
- **Wording:** use plain, precise English.

<br>

## Pace

- **One step at a time:** follow the steps in `docs/planning/README.md`, recorded in `brainstorming/claude/progress.md`. Stop at the end of each step so the maintainer can run its check.
- **Decision consistency:** align every change with the decisions already in the plan. Flag a contradiction; do not reopen a settled decision without a stated reason.
- **Propose, then write:** a decision belongs to the maintainer. Record it only after the maintainer confirms it.
