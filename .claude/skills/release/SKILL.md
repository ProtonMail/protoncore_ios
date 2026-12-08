---
name: release
description: Cut a ProtonCore release. Creates the version tag (GitLab or CLI), runs the github::mirror pipeline step to publish the tag to GitHub, and generates the changelog with git-lhc. Use when the user asks to release, tag, publish or cut a version of ProtonCore.
---

# ProtonCore release

Follow these steps in order. Do not skip ahead: the changelog step needs the tag to exist on GitLab and GitHub.

## 0. Pick the tag

- Tags are bare semver numbers with no `v` prefix (for example `39.0.0`, `38.1.0`).
- If the user did not give a tag, look at the latest one with `git tag --sort=-creatordate | head -5` and propose the next version. Ask the user to confirm it before you create anything.
- Confirm the tag does not already exist: `git tag -l {tag}` and `git ls-remote --tags origin {tag}` should both come back empty.

## 1. Create the tag (GitLab or CLI)

Pick one:

- **GitLab UI:** Repository → Tags → New tag. Enter the tag name, set the ref to the commit to release (usually the tip of `develop`), and create it.
- **CLI:** from a clean checkout of the commit to release:
  ```sh
  git fetch origin --tags
  git tag -a {tag} -m "{tag}" <commit>
  git push origin {tag}
  ```

Creating and pushing a tag is hard to undo once other people have pulled it. Confirm the tag name and target commit with the user before you push.

## 2. Run the github:mirror job

Pipelines do not run for tag pushes, so there is no tag pipeline to use. The mirror job (`github:mirror`, in the `github` stage, last in the pipeline) only runs on `develop` branch pipelines. `scripts/mirror_to_github.sh develop` pushes `develop` and every tag whose commit is on `develop`.

1. Find a `develop` pipeline on the tagged commit that contains the mirror job. Use `glab api "projects/:id/pipelines?sha={commit}"` and check each pipeline's jobs with `glab api "projects/:id/pipelines/{id}/jobs"`. Choose a pipeline with `source` `push`, since scheduled pipelines skip the mirror job.
2. Retry the `github:mirror` job in that pipeline with `glab api -X POST "projects/:id/jobs/{job_id}/retry"`. A job that already succeeded before the tag existed will not publish the tag, so the retry is required.
3. Wait for the job to reach `success`. If it fails, stop and show the job log. Do not push the tag to GitHub yourself.
4. Verify the tag actually reached GitHub: `git ls-remote --tags git@github.com:ProtonMail/protoncore_ios.git {tag}` must return the tagged commit. The mirror script skips tags whose commit is not on `develop` without failing, so a green job alone is not proof.

If no `develop` push pipeline on the commit contains the mirror job, stop and tell the user.

## 3. Generate the changelog

Run from the repository root, after the mirror job has finished:

```sh
mint run git-lhc describe -s {tag}
```

Show the output to the user. It is the release's changelog.

## Reporting

End with a short summary: the tag created, the commit it points to, the mirror job's status, and the changelog. If a step failed, say which one and show the error output. Do not claim the release is complete until all three steps have succeeded.
