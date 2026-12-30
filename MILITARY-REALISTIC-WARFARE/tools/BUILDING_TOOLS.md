# Building the verification tools

The game itself only needs **Roblox Studio**. The tools in this folder are an
optional quality pipeline used while developing the project:

| Tool | Needs | What it does |
|---|---|---|
| `build_places.py` | Python 3.9+ | Generates both `.rbxlx` files from `src/` and `environment.py` |
| `validate_rbxlx.py` | Python 3.9+, `luau-compile` (optional) | Structural validation of the generated places, compiles every embedded script |
| `verify_sources.sh` | `luau-compile`, `luau-analyze`, generated `roblox.d.luau` | Syntax + full type check of all 47 Luau files against Roblox's real API |
| `gen_roblox_types.py` | Python 3.9+ | Generates `roblox.d.luau` from Roblox's public API dump |
| `tests/run_tests.py` | Python 3.9+, `luau` | Runs the server logic inside a mocked Roblox runtime |

Nothing here is required to open or publish the places.

---

## 1. Luau command-line tools

`verify_sources.sh` and the tests use the official Luau CLI from
<https://github.com/luau-lang/luau>.

```bash
git clone https://github.com/luau-lang/luau
cd luau
git checkout 0.672
git apply /path/to/MILITARY-REALISTIC-WARFARE/tools/patches/luau-0.672-analyze-defs.patch
cmake -B build -DCMAKE_BUILD_TYPE=Release -DLUAU_BUILD_TESTS=OFF
cmake --build build --target Luau.Analyze.CLI Luau.Compile.CLI Luau.CLI -j
mkdir -p ~/luau-bin
cp build/luau-analyze build/luau-compile build/luau ~/luau-bin/
```

The patch (`tools/patches/luau-0.672-analyze-defs.patch`) adds a `--defs=FILE`
option to `luau-analyze` so a definitions file can be loaded without the
`--formatter=plain` path used by Roblox's own tooling. Newer Luau releases
expose definition files differently; 0.672 + the patch is the tested
combination.

Point the scripts at the binaries:

```bash
export LUAU_BIN=~/luau-bin          # used by verify_sources.sh
export LUAU_COMPILE=~/luau-bin/luau-compile   # used by validate_rbxlx.py
export LUAU=~/luau-bin/luau         # used by tests/run_tests.py
```

## 2. Roblox type definitions

Download Roblox's API dump and the companion Luau types (both are published by
Roblox in the `MaximumADHD/Roblox-Client-Tracker` repository):

```bash
mkdir -p ~/roblox-api && cd ~/roblox-api
curl -L -o API-Dump.json   https://raw.githubusercontent.com/MaximumADHD/Roblox-Client-Tracker/master/API-Dump.json
curl -L -o LuauTypes.d.luau https://raw.githubusercontent.com/MaximumADHD/Roblox-Client-Tracker/master/LuauTypes.d.luau
```

Generate the definitions file:

```bash
python3 tools/gen_roblox_types.py ~/roblox-api/API-Dump.json ~/roblox.d.luau \
    ~/roblox-api/LuauTypes.d.luau tools/roblox_datatypes.d.luau
export ROBLOX_DEFS=~/roblox.d.luau
export ROBLOX_API_DUMP=~/roblox-api/API-Dump.json   # enables property validation in build/validate
```

`tools/roblox_datatypes.d.luau` declares the built-in data types (`Vector3`,
`CFrame`, `Color3`, `UDim2`, …) and the instance globals (`game`, `workspace`,
`Enum`, `TeleportOptions`, …) that the API dump does not describe.

## 3. Running the pipeline

```bash
cd MILITARY-REALISTIC-WARFARE
tools/verify_sources.sh                       # syntax + type check (0 errors expected)
python3 tests/run_tests.py                    # 18 logic tests in the mocked runtime
python3 tools/build_places.py                 # rebuilds dist/*.rbxlx
python3 tools/validate_rbxlx.py               # validates the generated places
```

## 4. Notes on the mock runtime

`tests/mock_roblox.lua` is a small stand-in for the engine services the server
code touches: `Players`, `DataStoreService`, `MemoryStoreService`,
`TeleportService`, `CollectionService`, `RunService`, signals, a virtual-time
scheduler and the `Vector3`/`CFrame`/`Color3` data types. It is deliberately
minimal — it proves the server rules (validation, matchmaking, combat
bookkeeping, objectives, results, persistence) but it does **not** render
anything, run physics or reproduce Roblox's network behaviour. Those parts
must be verified in Studio and in the published experience (see `SETUP.md`).
