# Pure prompt mode

Paste the full file into your model's system prompt. [`constitution.yml`](../constitution.yml)

Send the task separately as a user message. Give the model access to the scoped
file and any checks it needs to verify the result.

## Example task

```text
Scope: app/models/user.rb only.
Task: Add full_name that joins first_name and last_name with a single space.
Do not change any other behaviour.
```

## Expected shape of response

1. Restate scope and constraints briefly.
2. Show evidence of current state (file content or hash).
3. Show the minimal diff.
4. Show the verification command, output, and exit status. Mark runtime claims
   `INCONCLUSIVE` when evidence is unavailable.
5. Close with an explicit status.

If scope or evidence is missing, or the change breaches a preservation rule,
report `REFUSED` or `INCONCLUSIVE` with a clear reason.
