# Exercise 15e – Docker in CI/CD

Repository: https://github.com/EnesWithr/M324_RENES_KAYA
Docker Hub: https://hub.docker.com/r/lemonwithenes/m324-app

```text
Pull request  → lint, format, test → build image (no push)
Push to main  → lint, format, test → build image → push to Docker Hub
```

Note: `Exercise2` (07e) and `ci.yml` (11e) were not in this repository yet, so I created them in this exercise:
a small Node.js app (`index.js`, `index.test.js`) with ESLint, Prettier and `node --test`.

## Task 1: Dockerfile for the app

`Exercise2/Dockerfile`:

```dockerfile
FROM node:22.24.0-bookworm-slim@sha256:bb1bfa8eeb0ecbb463fc52f1b689d147b73f53cc57ab6cf0d22eb27504e27070
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev
COPY index.js ./
USER node
CMD ["node", "index.js"]
```

**Expected output before running:** `docker build` downloads the Node base image, installs only the production dependencies (there are none, so `npm ci` adds 0 packages) and copies `index.js`.
`docker run --rm m324-app:local` prints `Hello, GIBZ! Welcome to m324-app.` and `2 + 3 = 5`.
In the first version the container then exits. After Task 5.2 it keeps running and prints a heartbeat line every 5 seconds until it is stopped with Ctrl+C.

**What does `--omit=dev` do?**
`npm ci --omit=dev` installs only the packages from `dependencies` and skips `devDependencies` (ESLint, Prettier, globals).
The tools for linting, formatting and testing are only needed in CI, not to run the app, so the image is smaller and has less attack surface.

**What does `.dockerignore` do? Which rules and why?**
`.dockerignore` excludes files from the build context that is sent to Docker. They can't end up in the image by accident (e.g. with `COPY . .`), and the build is faster.

| Rule | Why |
| --- | --- |
| `node_modules`, `npm-debug.log*` | Dependencies are installed fresh inside the image with `npm ci`. Local Windows modules must not be copied. |
| `.git`, `.gitignore`, `.vscode`, `.idea` | Version-control and editor files are not needed and can be large. |
| `Dockerfile`, `.dockerignore`, `compose*.yaml` | Build/dev configuration, not part of the app. |
| `*.test.js`, `eslint.config.js`, `.prettierrc*`, `.prettierignore`, `coverage` | Development-only files. |
| `.env`, `.env.*` | Secrets must never get into the build context or the image. |

**`devDependencies`:** `eslint`, `@eslint/js`, `globals` and `prettier` are in `devDependencies`. The app itself has no runtime dependencies.

**Why `USER node` instead of `root`?**
The official Node image has an unprivileged user `node`. If an attacker finds a vulnerability in the app, they only get the rights of this user and not root rights inside the container. That makes it much harder to change system files or break out of the container (principle of least privilege).

**Replacing the moving tag `node:22-slim`:**
I use `node:22.24.0-bookworm-slim` plus the image digest `@sha256:bb1bfa8e…`.
- `22.24.0` pins the exact Node.js patch version instead of "latest 22.x".
- `bookworm` pins the Debian release (`slim` alone can switch to a newer Debian, e.g. trixie).
- The digest identifies exactly one image, like a commit SHA for actions in 11e. Even if someone re-pushes the tag, the build stays the same (reproducible).
To update, I change the version and digest on purpose (e.g. via Dependabot/Renovate).

## Task 2: Docker Hub account and token

- Docker Hub account: `lemonwithenes`, repository `m324-app` (public, the image contains no secrets).
- Personal Access Token with **Read & Write** access and an expiration date.
- GitHub → Settings → Secrets and variables → Actions:
  - Variable `DOCKERHUB_USERNAME` = `lemonwithenes`
  - Secret `DOCKERHUB_TOKEN` = the token

**Difference between a variable and a secret?**
A **variable** (`vars.X`) is for non-sensitive configuration. It is stored in plain text, visible in the settings and printed normally in logs.
A **secret** (`secrets.X`) is stored encrypted, can't be read again after saving, is masked as `***` in logs, and is not passed to workflows from forked PRs.

**What to do if the token leaks?**
1. Revoke/delete the token on Docker Hub immediately (Account settings → Personal access tokens).
2. Create a new token and update the `DOCKERHUB_TOKEN` secret.
3. Check Docker Hub for unexpected pushes or changed images and remove anything suspicious.
4. Remove the token from wherever it leaked (e.g. rewrite the commit, delete the log) and find out how it happened.

This actually happened to me during the exercise: I accidentally pasted my first token into a chat. I deleted it on Docker Hub right away, created a new token and saved only the new one as the `DOCKERHUB_TOKEN` secret.

## Task 3: Build and push in the workflow

`ci.yml` now runs on `pull_request` **and** `push` to `main`. It has two jobs: `quality-checks` (lint, format, test) and `docker`.
Both use `actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1` (v7.0.1); `setup-node` is pinned to `8fccf151e3ba8038c300f83b40c8fd1e94f9c5ce` (v7.2.0).
I verified the SHAs via the GitHub API: the release tag `v7.0.1` of `actions/checkout` points to exactly this commit.

`scripts/docker-publish.sh` (executable, `100755` in Git):
- `set -euo pipefail` → stops on the first error, on unset variables and on errors inside pipes.
- Checks `DOCKERHUB_USERNAME`, `EVENT_NAME` and `1ef6ab10e2a3197a3f02faef151b673e99222ffd` and exits with `ERROR: required environment variable '…' is missing or empty`.
- Builds `Exercise2` with the tags `lemonwithenes/m324-app:latest` and `lemonwithenes/m324-app:<commit-sha>`.
- Only if `EVENT_NAME == push`: checks `DOCKERHUB_TOKEN`, runs `docker login --password-stdin`, pushes both tags, logs out.
- On a pull request: build only, no login, no push.

**Why `--password-stdin`?** With `--password <token>` the token would be a command-line argument. It could show up in the process list (`ps`), in the shell history and in logs. Through stdin it never appears in the command line, and Docker itself warns against `--password`.

**Local test:** `EVENT_NAME=pull_request 1ef6ab10e2a3197a3f02faef151b673e99222ffd=abc bash scripts/docker-publish.sh` without a username fails with
`ERROR: required environment variable 'DOCKERHUB_USERNAME' is missing or empty` (exit code 1), as intended.

**What does `needs` do? What happens if a test fails?**
`needs: quality-checks` makes the `docker` job wait until `quality-checks` is finished, and it only starts if that job succeeded.
If a test fails, `quality-checks` fails and the `docker` job is **skipped**, so a broken app is never built and pushed.

**Why push only on `push` to `main` and only build on a PR?**
A PR is code that hasn't been reviewed or merged yet. It should be checked (does the image still build?), but it must not overwrite `latest` on Docker Hub.
Only code that is merged into `main` is "released". Also, PRs (especially from forks) don't get secrets, so they couldn't log in anyway, and that is the safe behaviour.

### Test the workflow

- PR from branch `docker` → `main`: https://github.com/EnesWithr/M324_RENES_KAYA/pull/2 (run: https://github.com/EnesWithr/M324_RENES_KAYA/actions/runs/50284021080)
- Both jobs run, and the docker job only builds ("image built only, no login and no push").
- Failing test pushed → `quality-checks` failed, `docker` **skipped**: https://github.com/EnesWithr/M324_RENES_KAYA/actions/runs/50284190985
- After the merge, run on `main` with the image pushed: https://github.com/EnesWithr/M324_RENES_KAYA/actions/runs/50284958708
- Docker Hub tags `latest` and the commit SHA (`1ef6ab10e2a3197a3f02faef151b673e99222ffd`): https://hub.docker.com/r/lemonwithenes/m324-app/tags
- In the main run the step "Build and push image" builds the image, logs in to Docker Hub and pushes both tags. Both tags are publicly visible on Docker Hub afterwards.

## Task 4: Pull and run your image

```bash
docker image rm lemonwithenes/m324-app:1ef6ab10e2a3197a3f02faef151b673e99222ffd   # if it exists locally
docker pull lemonwithenes/m324-app:1ef6ab10e2a3197a3f02faef151b673e99222ffd
docker run --rm lemonwithenes/m324-app:1ef6ab10e2a3197a3f02faef151b673e99222ffd
```

The image is downloaded from Docker Hub, and the container prints the greeting and then a heartbeat line every 5 seconds (stop with Ctrl+C).

## Task 5: Development environment with Docker Compose

### Task 5.1 Development environment

`Exercise2/compose.dev.yaml`:

```yaml
services:
  app:
    image: node:22-slim
    working_dir: /app
    volumes:
      - ./:/app
      - node_modules:/app/node_modules
    command: sh -c "npm ci && node --watch index.js"

volumes:
  node_modules:
```

- The bind mount `./:/app` puts the local code into the container, so changes are visible immediately without rebuilding the image.
- The named volume `node_modules` keeps the Linux `node_modules` inside the container. It isn't overwritten by the bind mount and doesn't mix with the local Windows modules.
- Start: `docker compose -f compose.dev.yaml up -d`. Logs: `docker compose -f compose.dev.yaml logs -f app`.

### Task 5.2 Automatic restart

In the first version `index.js` only printed two lines, so the container stopped right after starting.
I added a `setInterval` that prints a line every 5 seconds, so the process (and the container) keeps running. A handler for `SIGINT`/`SIGTERM` lets `docker stop` and Ctrl+C end it cleanly.
After adding a `console.log()` in VS Code and saving, `node --watch` shows `Restarting 'index.js'` in the logs and the new line appears, with no rebuild needed.
