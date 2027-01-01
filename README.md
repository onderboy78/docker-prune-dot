# docker-prune-dot

Small bash helper that removes dangling Docker images and stopped containers.
It reads its defaults from a TOML file, prints a plan, and asks before deleting
anything. Written as a readable example for people learning shell scripting.

## Quick start

```sh
git clone https://github.com/onderboy78/docker-prune-dot.git
cd docker-prune-dot
./bin/docker-prune --dry-run
```

Dry run prints the plan only. Drop the flag when the numbers look right.

## Flags

| Flag | Meaning |
| --- | --- |
| `-c`, `--config PATH` | Config file to read (default `config/prune.toml`) |
| `-n`, `--dry-run` | Report the plan, remove nothing |
| `-y`, `--yes` | Skip the confirmation prompt |
| `-h`, `--help` | Print usage and exit |

Exit codes: `0` success, `1` aborted or runtime failure, `2` bad arguments or config.

## Configuration

`config/prune.toml` holds the defaults:

```toml
[runtime]
docker_bin = "docker"

[retention]
keep_images = 3
keep_containers = 2

[safety]
require_confirmation = true
```

`keep_images` and `keep_containers` leave the newest entries alone. Set either
to `0` to consider everything. `require_confirmation = false` suits cron jobs
where passing `--yes` every time would be redundant.

## Sample output

```text
$ ./bin/docker-prune
dangling images: 4
stopped containers: 1
keep images: 3
keep containers: 2
Remove these resources? [y/N] y
[docker-prune] cleanup finished
```

## How it works

`bin/docker-prune` parses the flags and calls into `lib/cleanup.sh`, which holds
the TOML reader, the collectors, and the removal helpers. The TOML reader is a
short `awk` program, so there is no Python or extra package to install.

## Safety notes

Run `--dry-run` first when the host matters. For unattended runs pick one of the
two paths: keep `require_confirmation = true` and pass `--yes` in the job, or
set the flag to `false` in the config and drop `--yes` from the command line.

## Tests

```sh
./tests/run-tests.sh
```

The tests swap `docker` for a stub script, so nothing on the host is touched.

## Limits

Only dangling images and containers in the `exited` state are handled. Volumes,
networks, and build cache are out of scope.
