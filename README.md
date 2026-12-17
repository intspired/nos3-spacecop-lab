# NOS3 + SpaceCOP Lab

<!-- TODO: One or two sentences in your own words. What is this repo, and who is it for?
     Hint: what NOS3 is, what SpaceCOP is, and that this guide gets them running together in a VMware VM. -->

[![NOS3 and SpaceCOP demo](https://img.youtube.com/vi/U1ZdWGMI7rw/maxresdefault.jpg)](https://www.youtube.com/watch?v=U1ZdWGMI7rw)

<!-- TODO: One line under the video saying what it shows. -->

## Overview

<!-- TODO: Explain how the pieces fit together, in your own words.
     Hints:
     - NOS3: NASA's open-source flight software simulator (cFS flight software, simulated hardware, COSMOS ground station)
     - SpaceCOP: the intrusion detection that ships as a NOS3 submodule
     - What you end up with: a simulated spacecraft you can command from COSMOS while SpaceCOP watches for suspicious behaviour
     Optional: a small text diagram (host > VMware VM > Ubuntu > Docker > NOS3 + SpaceCOP). -->

## Prerequisites and versions

<!-- TODO: Fill in from YOUR working setup. Put the exact versions you used, not guesses.
     Commands to check them: vmware --version, lsb_release -a, docker --version, git --version, python3 --version,
     and `git -C nos3 rev-parse --short HEAD` for the NOS3 commit you built. -->

| Component | Version tested | Notes |
|---|---|---|
| Host OS | | |
| VMware Workstation | | |
| Guest OS (Ubuntu) | | |
| VM sizing (RAM / CPU / disk) | | |
| Docker Engine | | |
| Git | | |
| Python | | |
| NOS3 commit | | |

## Quick start

Create the Ubuntu VM first (see [Setup step 1](#1-create-the-vm)), then inside the VM:

```bash
git clone https://github.com/intspired/nos3-spacecop-lab.git && cd nos3-spacecop-lab && ./setup.sh
```

`setup.sh` runs the five steps in `scripts/` in order, stops at the first one that
fails and tells you which it was. No logout is needed partway through: once
`01-install-deps.sh` has added you to the `docker` group, `setup.sh` runs the
remaining steps under `sg docker` so they pick the new group up straight away,
falling back to calling Docker through `sudo` if `sg` is unavailable.

The first build pulls Docker images and takes a long time; leave it running.

To run the steps yourself instead, or to re-run just one of them:

```bash
./scripts/00-check-host.sh       # checks Ubuntu version, RAM, disk and connectivity
./scripts/01-install-deps.sh     # installs Docker, Git and Python tooling
#    --> log out and back in here, or let setup.sh handle the docker group for you
./scripts/02-get-nos3.sh         # clones NOS3 and its submodules, including SpaceCOP
./scripts/03-build-launch.sh     # creates the venv, runs make prep / make / make launch
./scripts/04-enable-spacecop.sh  # switches to the SpaceCOP config and rebuilds
```

To shut the simulator down: `./scripts/stop.sh`

Everything here is re-runnable. `setup.sh` and every script under `scripts/` can be run
again after a failure: installed packages, an existing clone and an already-applied
config edit are all left alone. Re-running `setup.sh` after a complete run does rebuild
NOS3 from clean, which is slow — to just bring the simulator back up, use
`./scripts/03-build-launch.sh`.

Defaults can be overridden with environment variables, for example
`NOS3_DIR=/opt/nos3 ./setup.sh`.

## Setup

<!-- The steps below are the manual walkthrough. Each script in scripts/ automates one step, so say which script matches each step. -->

### 1. Create the VM

<!-- TODO: Your steps for creating the Ubuntu VM in VMware (ISO, disk size, RAM, CPUs, VMware Tools).
     Checkpoint: what should the reader see when this step worked? -->

### 2. Install dependencies in the VM

Automated by **`scripts/01-install-deps.sh`**. Run **`scripts/00-check-host.sh`** first to confirm
the VM meets the requirements.

NOS3 prerequisites:

```bash
sudo apt-get update
sudo apt-get install -y git python3-pip python3-venv python3-dev
```

Then Docker Engine, following Docker's official Ubuntu instructions:

```bash
sudo apt-get install -y ca-certificates curl
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] \
https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
  | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

sudo apt-get update
sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
```

Finally, run Docker without `sudo`:

```bash
sudo groupadd -f docker
sudo usermod -aG docker "$(id -un)"
```

Log out and back in (or reboot) so the group membership takes effect.

> The NOS3 installation page lists the Docker commands without the `sources.list.d/docker.list`
> line. It is needed: `docker-ce` is not in the Ubuntu archive, so `apt` cannot find the package
> until Docker's repository is added.

**Checkpoint:** `docker run hello-world` works without `sudo`.

### 3. Get NOS3 and SpaceCOP

Automated by **`scripts/02-get-nos3.sh`**.

```bash
git clone https://github.com/nasa/nos3.git ~/nos3
cd ~/nos3
git submodule update --init --recursive
```

SpaceCOP ships as the `components/spacecop` submodule, so the recursive submodule
update is what pulls it in. Expect this to take a while.

**Checkpoint:** SpaceCOP appears in the submodule list, with a commit SHA and no leading `-`:

```bash
git -C ~/nos3 submodule status --recursive | grep -i spacecop
```

A leading `-` means the submodule is registered but not initialised — re-run the
`git submodule update --init --recursive` above.

### 4. Build and launch NOS3

Automated by **`scripts/03-build-launch.sh`**.

```bash
cd ~/nos3
make prep
python3 -m venv .venv
source .venv/bin/activate
make
make launch
```

`make prep` only needs to run on the first build. The script tracks this and skips it
afterwards; force it again with `./scripts/03-build-launch.sh --prep`.

**Checkpoint:** COSMOS opens and shows the spacecraft connected, with telemetry counters
increasing.

<!-- TODO: say roughly how long the first build took on your VM. -->

### 5. Enable SpaceCOP

Automated by **`scripts/04-enable-spacecop.sh`**.

Point the mission config at the research spacecraft config, which is the one with
SpaceCOP enabled. In `~/nos3/cfg/nos3-mission.xml`:

```xml
<sc-1-cfg>spacecraft/sc-research-config.xml</sc-1-cfg>
```

Then rebuild and relaunch:

```bash
cd ~/nos3
make stop
make clean
make
make launch
```

The script backs the original config up to `cfg/nos3-mission.xml.orig` before editing,
and `./scripts/04-enable-spacecop.sh --revert` restores it and rebuilds.

**Checkpoint:** the flight software (cFS) terminal shows the SpaceCOP app initialising
during startup.

### 6. First test

A harmless way to make SpaceCOP report something is to step the spacecraft clock:

1. Launch with SpaceCOP enabled (step 5).
2. In COSMOS, open **Command Sender**.
3. Send the cFE **Time Set** command to advance cFS time.
4. Watch the flight software terminal.

SpaceCOP treats the time jump as a temporal anomaly and raises an EVS message mapping it
to [**GNTM-6**](https://sparta.aerospace.org/related-work/iob/GNTM-6), the SPARTA Indicator
of Behavior for time desynchronisation. The related SPARTA technique is
[EX-0012.12 System Clock](https://sparta.aerospace.org/technique/EX-0012/12/).

<!-- TODO: paste the EVS message from your own run here, and add a screenshot in docs/img/. -->

### 7. Stop and clean up

Automated by **`scripts/stop.sh`**.

```bash
cd ~/nos3
make stop
docker ps          # confirm no NOS3 containers are left
```

`make clean` additionally removes the build output, and `make uninstall` removes the
Docker images NOS3 installed.

Once the simulator has stopped, shut the guest down from inside Ubuntu
(`sudo shutdown -h now`, or the desktop power menu) rather than suspending or powering
off the VM from VMware, so the containers and filesystem close cleanly.

## Troubleshooting

<!-- TODO: Problems YOU actually hit and how you fixed them. One entry each:
     **Symptom:** ...  **Cause:** ...  **Fix:** ...
     Also worth a line: the SpaceCOP rules that are off because flight software runs in Docker (link NASA's limitations page). -->

## References

**NOS3**

- [nasa/nos3](https://github.com/nasa/nos3) — the official NASA repository
- [NOS3 documentation](https://nos3.readthedocs.io/en/latest/) — ReadTheDocs
- [Scenario — Installation](https://nos3.readthedocs.io/en/latest/Scenario_Install.html) — prerequisites, Docker setup and VM sizing
- [Architecture](https://nos3.readthedocs.io/en/latest/Architecture.html) — how the containers fit together
- [Scenario — COSMOS](https://nos3.readthedocs.io/en/latest/Scenario_COSMOS.html) — the ground station
- [Scenario — Nominal Operations](https://nos3.readthedocs.io/en/latest/Scenario_Nominal_Ops.html)

**SpaceCOP**

- [Scenario — SpaceCOP](https://nos3.readthedocs.io/en/latest/Scenario_SpaceCOP.html) — the config change and the GNTM-6 walkthrough
- [NOS3 SpaceCOP Limitations](https://nos3.readthedocs.io/en/latest/NOS3_SpaceCOP_Limitations.html) — detections that are degraded because cFS runs in Docker
- [the-aerospace-corporation/spacecop-ce](https://github.com/the-aerospace-corporation/spacecop-ce) — SpaceCOP upstream

**SPARTA**

- [SPARTA](https://sparta.aerospace.org/) — The Aerospace Corporation's space system attack framework
- [Indicators of Behavior](https://sparta.aerospace.org/related-work/iob) — the full IOB list
- [GNTM-6](https://sparta.aerospace.org/related-work/iob/GNTM-6) — the IOB raised by the step 6 test
- [EX-0012.12 System Clock](https://sparta.aerospace.org/technique/EX-0012/12/) — the related technique

## Disclaimer

<!-- TODO: In your own words. Points to cover:
     - Not affiliated with or endorsed by NASA
     - Lab and education use only, on a simulator you run yourself
     - NOS3 and SpaceCOP are under their own licences; this repo only documents setup and does not redistribute them -->
