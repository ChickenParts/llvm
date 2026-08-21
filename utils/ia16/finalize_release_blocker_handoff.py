#!/usr/bin/env python3
from pathlib import Path
import re
import sys

ROOT = Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
PROMPT = ROOT / "llvm/docs/IA16AcceptancePrompt.md"
text = PROMPT.read_text()
old = "agent/ia16-acceptance-candidate"
new = "agent/ia16-release-blockers-acceptance"
if old not in text:
    raise RuntimeError(f"{PROMPT}: old candidate branch not found")
text = text.replace(old, new)

remote_note = """## Remote name

The checkout remote is not required to be named `origin`. Set `REMOTE` to the
remote that contains `ChickenParts/llvm` (for example `github`) and substitute
`$REMOTE` anywhere an example command would otherwise use `origin`:

```sh
REMOTE=${REMOTE:-github}
git remote get-url "$REMOTE" >/dev/null 2>&1 || REMOTE=origin
```

"""
if "## Remote name" not in text:
    marker = "## Non-negotiable rules\n"
    pos = text.find(marker)
    if pos < 0:
        raise RuntimeError(f"{PROMPT}: rules heading not found")
    text = text[:pos] + remote_note + text[pos:]

# Make the concrete fetch/reset examples remote-neutral without changing the
# immutable EXPECTED_SHA requirement.
text = re.sub(r"git fetch origin ([^\n]+)", r'git fetch "$REMOTE" \1', text)
text = text.replace("origin/agent/ia16-release-blockers-acceptance",
                    '"$REMOTE/agent/ia16-release-blockers-acceptance"')
PROMPT.write_text(text)
print("acceptance handoff finalized")
