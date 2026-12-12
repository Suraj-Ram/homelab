# Nouveau driver for Quadro K420 GPU

## Context

The NAS runs Unraid 7.4.1 (kernel `6.18.64-Unraid`) on an Intel Core i7-4790 with a discrete NVIDIA Quadro K420 (`GK107GL`, PCI `01:00.0`, `[10de:0ff3]`, 1024 MiB VRAM). The Intel HD Graphics 4600 iGPU is not exposed in `lspci` and BIOS access is not available to enable it.

Containers such as `browserhost` ([0013](0013-browserhost-cdp-network.md)) need hardware-accelerated OpenGL/WebGL so Chromium does not fall back to blocklisted software rendering.

The Quadro K420 is a Kepler-architecture GPU (2014). NVIDIA's last proprietary Linux driver branch for Kepler is `470.xx` (`470.256.02`), which reached EOL in September 2024 and no longer compiles against Linux 6.12+ kernels. The official Unraid Nvidia Driver plugin (`unraid/unraid-nvidia-driver`) dropped `470.xx` in Unraid 7.x and moved its legacy branch to `580.xx` (Maxwell/Pascal/Volta). For `6.18.64-Unraid`, the lowest available prebuilt package is `nvidia-580.196.07`, which does not bind to `10de:0ff3`.

## Options

1. **Install the Unraid Nvidia Driver plugin.** Cannot drive the Quadro K420 on Unraid 7.4.1; `nvidia-smi` fails because no `470.xx` build exists for kernel 6.18.
2. **Replace the GPU** with a Turing+ card (active `620.xx` / Open Kernel Module branch, e.g. Quadro T400 or GTX 1650) or Pascal card (`580.xx` legacy branch) and use the Unraid Nvidia Driver plugin. Solves CUDA, NVENC, and `runtime: nvidia`, but requires new hardware.
3. **Enable the Intel i7-4790 iGPU (`i915`) in BIOS.** Blocked because BIOS access is not currently available.
4. **Pass the Quadro K420 through to a Linux VM** pinned to kernel `<=6.11` with `nvidia-470.256.02` and run containers inside that VM. Heavy operational overhead and keeps workloads pinned to an EOL driver and kernel.
5. **Enable the built-in `nouveau` kernel module** on Unraid 7.4.1 and pass `/dev/dri` to containers using Mesa (`nvc0`). No hardware purchase, no BIOS access, no OS downgrade, and no third-party plugin.

## Choice

Option 5.

Unraid 7.4.1 ships `/lib/modules/6.18.64-Unraid/kernel/drivers/gpu/drm/nouveau/nouveau.ko.xz`, blacklisted by default in `/etc/modprobe.d/nouveau.conf`. Kepler (`GK107`) works with Mesa's `nvc0` driver for hardware OpenGL 4.3 / OpenGL ES 3.2 / WebGL without external signed firmware.

Persistence is a 0-byte `/boot/config/modprobe.d/nouveau.conf` on the flash drive. At boot, `/etc/rc.d/rc.modules.local` installs files from `/boot/config/modprobe.d/` into `/etc/modprobe.d/`, overriding the stock `blacklist nouveau` rule so `nouveau` loads automatically and creates `/dev/dri/card0` (`0660`) and `/dev/dri/renderD128` (`0666`).

Containers that need GPU acceleration mount `/dev/dri` via Compose `devices:` instead of using `runtime: nvidia` or `NVIDIA_*` environment variables.

## Consequences

- **Works:** Hardware OpenGL and WebGL 1/2 in Docker containers via `/dev/dri` and Mesa (`libdrm-nouveau2`, `libgl1-mesa-dri`, `libegl-mesa0`).
- **Does not work:** `nvidia-smi`, Docker `runtime: nvidia`, CUDA, NVENC/NVDEC hardware video transcoding, and Vulkan (Mesa NVK requires Turing+).
- **Chromium flags:** Chromium blocklists Nouveau by default and Xvfb has no hardware GLX, so headless/Xvfb browser containers need EGL (`--use-gl=angle --use-angle=gl-egl`) and `--ignore-gpu-blocklist`.
- **Performance:** Nouveau runs Kepler cards at boot clocks; adequate for WebGL, not for heavy 3D workloads.
- **Reversible:** If the K420 is later replaced with a Turing+ NVIDIA card, delete `/boot/config/modprobe.d/nouveau.conf`, reboot so Unraid's stock Nouveau blacklist takes effect again, and switch to the Unraid Nvidia Driver plugin.
