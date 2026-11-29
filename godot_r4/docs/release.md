# Publishing and releases

Development happens in the lab repository (`r4ge-lab`: the whole project, the disc image, the extracted assets, the
decompilation, the Godot project). Its only remote, `origin`, is the local GitLab (`snake/r4ge-lab`), with no CI.

The builds and releases live in a second, private repository on gitlab.com, `snake_p/r4ge`: the Godot project only,
without any of the original game's data. Nobody commits there; the lab publishes snapshots to it.

```
r4ge-lab (local GitLab, origin)           the whole project, day-to-day work
        |  tools/publish_clean.sh          filtered snapshot of the committed HEAD
        v
gitlab.com/snake_p/r4ge (private)          branches devel / stable, pipeline .gitlab-ci.yml
        |  runner srv-r4ge (lab server)    build Linux + Windows
        v
Releases (stable)                          the two archives in the package registry
```

## Day to day

1. Work and commit in `r4ge-lab`, push to `origin` as usual. Nothing is built.
2. `tools/publish_clean.sh` (at the lab's root): publishes the committed HEAD on `devel`. The pipeline builds Linux and
   Windows; the two zips are the job's artifacts (Build > Jobs > `build`, kept 30 days). A test build, no release.
3. `tools/publish_clean.sh stable`: publishes the same on `stable`. The pipeline builds again and makes a release
   `R4GE-<version>-<date>-<commit>` (tag `stable-<version>-<date>-<commit>`; the version: `project.godot`'s
   `application/config/version`) (Deploy > Releases; its description `tools/clean_repo/RELEASE_NOTES.md`, then how to
   start), its two zips in the package registry (Deploy > Package registry,
   package `r4ge`). A merge request `devel` → `stable` on gitlab.com does the same.

`tools/publish_clean.sh --dry-run` builds the tree in the working copy and shows the change, without committing or
pushing. Only committed work is published (`git archive HEAD`), never the working tree's changes. A publish that
changes nothing pushes nothing (on a new branch, it still creates the branch: that is how `stable` gets a build of the
same commit as `devel`).

## What is published

`tools/publish_clean.sh` keeps a list of what goes and what stays (`INCLUDE`, `EXCLUDE` in the script):

- **In**: `godot_r4/` (code, shaders, scenes, fonts, themes, tests, docs, the helpers `bin/r4_ffb*`, `bin/r4_flac*`,
  `bin/SDL3.dll`), the native module's sources and build files (`native/src`, `native/CMakeLists.txt`,
  `native/mingw-w64.cmake`, `native/car_fields.txt`, `tools/build_native.sh`, `tools/gen_car_core.py`).
- **Out**: the game's data in `godot_r4/data` (`cars`, `courses`, `gp`, `intro`, `sound`, `tables.json`, the
  `data/menu` images taken from the game: the same files as the "(no game assets)" export presets leave out),
  `icon_r4.svg`, the native module's built libraries (the pipeline builds them), and everything else in the lab
  (`assets/`, `decomp/`, `extract/`, `work/`, the disc image).

The tree is replaced as a whole on each publish (a file removed from the lab disappears from the repository too), and
`tools/clean_repo/` is copied over it: the repository's `README.md`, `.gitignore` and `.gitlab-ci.yml`. Before
committing, the script refuses to go on if it finds game data in the tree. Each commit there takes the lab commit's
subject, and its body names the lab commit (`Snapshot of r4ge-lab <sha>`).

Settings: `R4_CLEAN_REMOTE` (the repository, `git@gitlab.com:snake_p/r4ge.git` by default; SSH key `sPC` on the
gitlab.com account) and `R4_CLEAN_CLONE` (its working copy, `~/.cache/r4ge-gitlab` by default, outside the lab; it can
be deleted, the next publish clones the repository again).

## The pipeline

`tools/clean_repo/.gitlab-ci.yml`, one job `build`, on each push to `devel` or `stable` (or run by hand from
Build > Pipelines). It carries the tag `r4ge`, so only the project runner below takes it.

1. A `debian:bookworm-slim` container, with CMake, Ninja, g++, MinGW-w64 (POSIX threads), curl, zip, jq.
2. Godot 4.7.2 and the export templates of the two platforms (taken from the 1.3 GB templates archive), downloaded
   once, then from the cache `godot-4.7.2`.
3. The native module (`tools/build_native.sh release linux`, then `windows`, `JOBS=8` compile jobs). The cache
   `native-4.7.2` keeps godot-cpp, its build and the libraries; a hash of `native/`, `tools/build_native.sh` and the
   Godot version, kept in `native/build/.sources`, says whether the cached libraries fit: same hash, no build; other
   hash, only what changed is rebuilt (GitLab's cache keys can only hash 2 files, hence the script's own hash).
4. The export of the two "(data from the disc)" presets (the players' game: no game data, `addons/r4_export` writes no `R4.pck`), a
   check that the executable, the `.pck` and the native module are there for each platform, then
   `R4GE-<version>-<date>-<commit>-linux.zip` and `-windows.zip`.
5. On `stable` only: the two zips uploaded to the generic package registry (`packages/generic/r4ge/<version>-<date>-<commit>/`),
   then the release, its tag made on the commit, linking them. The job's own token (`CI_JOB_TOKEN`) does both.

Times on the lab server: about 7 minutes with empty caches, about 1.5 minutes with both caches (no change in
`native/`). Each release adds about 70 MB to the package registry (gitlab.com's free storage: 10 GB a project);
old packages and releases are deleted by hand.

The released game needs the original game's data: `R4.pck` beside the executable (exported from the lab, see
[the README](../README.md#exporting)), or rebuilt from the player's disc image (`--data-from-disc`,
[assets.md](assets.md)).

## The runner

The project's instance runners (gitlab.com's shared runners) are off: the builds run on the lab server, in the same
`gitlab-runner` container as the local GitLab's runner (`srv-docker`), registered a second time for gitlab.com:

- `srv-r4ge`, a project runner of `snake_p/r4ge` (Settings > CI/CD > Runners), tag `r4ge`, untagged jobs refused,
  docker executor, default image `debian:bookworm-slim`. It only polls gitlab.com (outgoing HTTPS): no port open.
- Registered with
  `docker exec gitlab-runner gitlab-runner register --non-interactive --url https://gitlab.com --token glrt-… --executor docker --docker-image debian:bookworm-slim --description srv-r4ge`
  (the token from New project runner); the runner reloads `config.toml` by itself, no restart.
- `concurrent = 1`: a job of the local GitLab and one of gitlab.com wait for each other.
- The caches stay on the server, in the runner's Docker volumes (no shared cache: the log's "Could not create cache
  adapter" lines are expected).

Following a build without the web page: `docker logs gitlab-runner` on the server (`Checking for jobs... received`
with the job's number, then `Job succeeded` or `Job failed` with `duration_s`; the log has ANSI colour codes).

To register it again (a new token, another server): delete the `[[runners]]` block `srv-r4ge` from the runner's
`config.toml` (or `gitlab-runner unregister --name srv-r4ge`), create a new project runner on gitlab.com with the tag
`r4ge`, then the command above.

## Building by hand

What the job does, on a Linux machine: Godot 4.7.2 as `godot` in the `PATH` with its export templates;
`tools/build_native.sh release linux` and `tools/build_native.sh release windows` (CMake, Ninja, MinGW-w64; `JOBS=N` to
limit the compile jobs); `godot --headless --path godot_r4 --import`; then
`godot --headless --path godot_r4 --export-release "Linux (data from the disc)" out/linux/R4GE.x86_64` and
`"Windows Desktop (data from the disc)"` to `out/windows/R4GE.exe`.
