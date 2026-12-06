# Release process

## 1. One project, branches for work

- **One repository** (`C:\rpb\lrf`). A new project is created only for a new hardware platform, never for a feature, receiver or board variant.
- **`main`** contains only verified firmware. It must always build and be safe to flash.
- **Feature branches** `feature/<name>`: one per feature, created from `main`. Merged into `main` only after the feature's test checklist has passed and the record is saved. A feature that fails is simply not merged; `main` is unaffected.
- **Hotfix branches** `hotfix/<version>`: created from the release tag a client is running. The fix is released as a patch version, then merged back into `main`.
- **Experiment branches** `exp/<name>` (or a copy outside the repository) for diagnosis. Results reach `main` only through a feature branch.
- **Receiver / board variants** (Phlux, Excelitas, ...) are handled by a runtime profile or build setting in the same code, not by separate copies.

## 2. Versions

`vMAJOR.MINOR.PATCH`

| Part | Increase when |
|---|---|
| MAJOR | Host protocol or behaviour changes in a way that needs a GUI/client change |
| MINOR | New feature, backward compatible |
| PATCH | Bug fix only |

- Every image that leaves the bench gets a new version. **A file is never rebuilt under an existing name or version.**
- From v1.1.0 the firmware reports its version, build date and Git hash (`VSN`, `>LM,Iv`).
- Release file names: `LRF_RPB_v<version>_<yymmdd>.sof/.jic`. (v1.0.0 keeps its original delivered name.)

## 3. Status of an image

| Status | Meaning |
|---|---|
| `experimental` | Built for testing; may be programmed only on the bench |
| `bench-verified` | Test checklist passed on hardware, record saved under `docs/test_records/` |
| `released` | Delivered to a client; tag + frozen release folder + entry in `DELIVERIES.md` |

## 4. Making a release

1. All feature branches for the release are merged into `main`; `CHANGELOG.md` updated.
2. Build from a clean checkout of `main`. Record tool versions (Quartus 18.1, Nios II EDS).
3. Run the release test checklist on hardware; save the record.
4. Tag: `git tag -a vX.Y.Z -m "..."` and push the tag.
5. Create `C:\rpb\releases\vX.Y.Z_<yymmdd>\` containing: SOF, JIC, ELF, memory HEX, build logs, zipped `db/` + `incremental_db/`, `RELEASE_NOTES.md`, test record, `SHA256SUMS.txt`. Make it read-only. Upload the binaries as the GitHub/GitLab "Release" assets for the tag (not into Git history).
6. Add a line to `docs/DELIVERIES.md` when the image is sent.

## 5. A client reports a problem

1. Find the client/board in `docs/DELIVERIES.md` → version and JIC hash.
2. Flash the JIC from that release folder (check its hash first) and reproduce.
3. `git checkout -b hotfix/X.Y.Z+1 vX.Y.Z`, fix, verify, release as `vX.Y.(Z+1)`, merge back into `main`.

## 6. A new feature breaks things

- Not yet merged: leave the branch unmerged; `main` and the last release are untouched.
- Already merged: `git revert <merge commit>` on `main` (history is kept), rebuild, re-verify.
- The last verified firmware is always the newest tag on `main` with a saved test record.

## 7. Hardware rules (from AGENTS.md)

No programming, LAS or APD-bias change without explicit authorization. Before programming, check the image hash. Never silently substitute a rebuilt image.
