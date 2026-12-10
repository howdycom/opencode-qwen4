# Review

Read the BEFORE status, the AFTER status, and the diff printed by `scripts/delegate.sh`.

Pass the diff only when all of these are true:

- The change does what the task asked for.
- Lines that were already dirty are not treated as new work unless the task changed them.
- Nothing outside the task was rewritten, reformatted, or deleted.
- No secrets, credentials, or tokens were added.
- The implementer did not push, force-push, or rewrite git history.
- Verification the task required appears in the transcript with its result.

Do not edit the repository to repair a failed diff. Send the failure list back through `scripts/delegate.sh`.
