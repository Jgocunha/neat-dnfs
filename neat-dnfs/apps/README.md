# Examples

Three executables, each built from one `.cpp` file in
[`apps/`](https://github.com/Jgocunha/neat-dnfs/tree/main/neat-dnfs/apps) plus the shared
`neat_tools/solution_registry.h/.cpp` (task lookup + CLI parsing). In a release archive
they are in `bin/`, next to this file; in a build tree they are in the build output
directory (`build/x64-release/Release/` on Windows, `build/` on Linux/macOS).

| Executable | Source | What it does |
|---|---|---|
| `neat-dnfs-evol` | `neat_dnfs_evol.cpp` | Evolves a task from a minimal (or ablation-seeded) genome |
| `neat-dnfs-inc-evol` | `neat_dnfs_incremental_evolution.cpp` | Evolves a task starting from a loaded template solution |
| `neat-dnfs-sol-eval` | `neat_dnfs_solution_evaluation.cpp` | Loads a template solution and repeatedly calls `evaluate()` — no evolution |

Every binary supports `--list` (print available tasks and ablations) and
`--help` (print all flags).

## Running

The executables are command-line programs: run them from a terminal, with the flags below.
Double-clicking `neat-dnfs-evol` or `neat-dnfs-inc-evol` starts it with no flags, which
evolves the default task at the full experiment size from `config/neat_dnfs.json` (50 runs
of 1000 solutions for up to 200 generations) and can take hours; the window closes when it
ends.

On Windows, open PowerShell in the folder the archive was extracted to:

```powershell
.\bin\neat-dnfs-evol.exe --list
.\bin\neat-dnfs-evol.exe --task xor --runs 1 --pop 50 --gens 20
```

On Linux and macOS:

```bash
./bin/neat-dnfs-evol --list
./bin/neat-dnfs-evol --task xor --runs 1 --pop 50 --gens 20
```

The remaining examples leave out the `.\bin\` or `./bin/` prefix.

### Where results go

Results are written to `data/<Task>/<date time>/`, under a `data/` folder created on the
first run:

- from a release archive, in the directory you run from (the *current* directory, not the
  one holding the executable);
- from a build tree, in the source tree's `data/` folder, whatever the current directory;
- with `NEAT_DNFS_DATA_DIR` set, in `$NEAT_DNFS_DATA_DIR/data/`, in both cases.

`config/` and `templates/` are read from `share/neat-dnfs/` in a release archive, found
relative to the executable, so the extracted folder can be moved anywhere. Set
`NEAT_DNFS_ROOT` to use another directory holding `config/` and `templates/`.

## Flags

| Flag | Applies to | Meaning | Default |
|---|---|---|---|
| `--task NAME` | all | Task to run (see `--list`) | `selection-instability` (evol) / `ior` (inc-evol, sol-eval) |
| `--ablation NAME` | evol, inc-evol | Ablation preset to apply before `initialize()` (see `--list`) | none (baseline) |
| `--template PATH` | inc-evol, sol-eval | Template JSON to load a starting solution from | the task's own template under `templates/` |
| `--runs N` | evol, inc-evol | Number of independent `Population::evolve()` runs | `SolutionConstants.numberRuns` from config |
| `--pop N` | evol, inc-evol | Population size per run | `SolutionConstants.populationSize` from config |
| `--gens N` | evol, inc-evol | Max generations per run | `SolutionConstants.numberGenerations` from config |
| `--target F` | evol, inc-evol | Ends a run early once every partial fitness of the best solution exceeds F | `SolutionConstants.targetFitness` from config |
| `--evals N` | sol-eval | Number of `evaluate()` calls | 20 |
| `--config PATH` | all | Reference hyperparameter JSON | `config/neat_dnfs.json` |

Available tasks: `and`, `xor`, `detection-instability`, `memory-instability`,
`selection-instability`, `memory-trace`, `dmts`, `ior`, `hri-packaging`.

Available ablations: `no-growth-io-only`, `no-growth-reference-hidden-field-count`,
`no-speciation`, `no-crossover`, `random-initial-topology`.

## Configuration

Hyperparameters are loaded at startup, not compiled in. `config/neat_dnfs.json` is the
complete reference set; `config/solutions/<task>.json` is that task's *sparse* override of
it, holding only the values that differ for that experiment — its fitness weights, and
anything else it needs (a different `DimensionConstants.xSize`, say, or a different
`AblationConstants.referenceHiddenFieldsMin`). The two are deep-merged and the merged
result is validated strictly, so a missing key or a wrong-length weight array is a startup
error rather than a silently wrong run.

Ablation presets live in `config/ablations/` and are the third layer, merged over the first
two when `--ablation` is passed; adding a file adds a preset, with no code change. A preset
is sparse like a solution override, and may carry a `SolutionConstants` block to hold the run
protocol steady across conditions. Where a preset needs a value that is a property of the
experiment rather than of NEAT, it names the reference instead of hardcoding a number —
`"seedHiddenFieldsMin": "referenceHiddenFieldsMin"`.

Full precedence, later wins:

```text
config/neat_dnfs.json -> config/solutions/<task>.json -> config/ablations/<name>.json -> CLI flags
```

See the [First Steps wiki page](https://github.com/Jgocunha/neat-dnfs/wiki/First-Steps) for the user-facing guide.

## Examples

List everything a binary accepts:

```bash
neat-dnfs-evol --list
neat-dnfs-evol --help
```

Evolve XOR from scratch with the defaults:

```bash
neat-dnfs-evol --task xor
```

Evolve AND with a smaller population/generation budget, for a quick local check:

```bash
neat-dnfs-evol --task and --runs 5 --pop 100 --gens 50 --target 0.9
```

Run one ablation condition on a task:

```bash
neat-dnfs-evol --task and --ablation no-crossover --runs 30 --pop 500 --gens 200 --target 0.9
```

Sweep a task across the control and every ablation (bash):

```bash
for a in "" no-growth-io-only no-growth-reference-hidden-field-count no-speciation no-crossover random-initial-topology; do
    neat-dnfs-evol --task and ${a:+--ablation $a} --runs 30 --pop 500 --gens 200 --target 0.9
done
```

Each arm writes to its own `data/<Task>/` or `data/<Task> <Ablation>/` folder, so the
[analysis dashboard](https://github.com/Jgocunha/neat-dnfs/tree/main/neat-dnfs/analysis) lists every one as a separate experiment with no extra setup.

Continue evolving inhibition-of-return from its checked-in template:

```bash
neat-dnfs-inc-evol --task ior
```

Continue evolving delayed-match-to-sample from a specific saved solution instead of the task's
default template:

```bash
neat-dnfs-inc-evol --task dmts --template "C:/path/to/solution.json" --runs 20
```

Evaluate a loaded solution 5 times and print its fitness each time:

```bash
neat-dnfs-sol-eval --task ior --evals 5
```

Evaluate a specific saved solution instead of the task's default template:

```bash
neat-dnfs-sol-eval --task memory-trace --template "C:/path/to/solution.json" --evals 10
```
