from __future__ import annotations

import argparse
import asyncio
import contextlib
import difflib
import io
import math
import os
import signal
import subprocess
import sys
from dataclasses import replace
from enum import Enum
from importlib.metadata import PackageNotFoundError, version
from pathlib import Path

from .load import changed_pipeline_files, load_dag
from .model import Admission, Dag, DagError, Layout
from .plan import Status, accept_tools, adopt, plan
from .reuse.relabel import relabel
from .reuse.evidence import Compare
from .state.store import Store
from .execute.options import Options
from .report import run_text, status as status_report
from .report.plan_text import adoption_lines
from . import clean, confirm, release, runs, tools
from .slurm import node, probe, site
from .slurm.controller import set_up_path
from .slurm.profile import load as load_profile
from .schema import VERSION as DAG_VERSION
from .selection import ForceSelection, Selected, Selection, parse_entities, parse_products, parse_stages, select
from .workflow import ExplainCommand, PlanCommand, PlanningCommand, PlanningOptions, RunCommand, plan_or_run

SPIT_SUFFIXES = (".spitin", ".spit", ".spitout")
UNITS = {"K": 1024, "M": 1024**2, "G": 1024**3, "T": 1024**4}

FILES_HELP = """\
what to run: a .spitdag (or - for one on stdin), or what `spit dag` takes,
which spit-bash then runs for you: a .spitin recipe, a .spit pipeline and
its .spitout (or - for one on stdin), or a .spit pipeline with --root"""


class Action(str, Enum):
    PLAN = "plan"
    EXPLAIN = "explain"
    RUN = "run"
    MOVE = "move"
    ADOPT = "adopt"
    ACCEPT_TOOLS = "accept-tools"
    LOG = "log"
    PRUNE = "prune"
    RESTORE = "restore"
    CLEAN = "clean"
    CHECK_SITE = "check-site"
    RELEASE = "release"
    STATUS = "status"


PLANS = (Action.PLAN, Action.EXPLAIN, Action.RUN)
READS = (*PLANS, Action.MOVE)


HELP = {
    Action.PLAN: "report which jobs would run, be checked, skip or be blocked",
    Action.EXPLAIN: "explain one job's decision: its recorded and current fingerprint and checks,\n"
    "the files that differ from the record, and the upstream jobs that will rewrite its inputs",
    Action.RUN: "run every job that is not current or blocked, and check current jobs whose checks changed",
    Action.MOVE: "move the outputs whose paths the pipeline changed to the paths it now gives, running no job;\n"
    "a job is moved only if its work and inputs are as recorded and its outputs as its run left them",
    Action.ADOPT: "record jobs whose files already exist as current, without running them",
    Action.ACCEPT_TOOLS: "take the tools as they are now as those current jobs ran with, so a tool's upgrade\n"
    "or a new tool reruns no job that has not changed otherwise",
    Action.LOG: "list each chosen job's logs, from every run that kept one, newest first",
    Action.PRUNE: "remove all but the newest run folders, keeping the log of each job whose current outputs a run made",
    Action.RESTORE: "put back the outputs a run replaced, with the records they had; the outputs there now are kept\n"
    "in a new run folder, so a restore can be undone the same way",
    Action.CLEAN: "list every file and folder under FOLDER that the DAG does not explain, and with --yes delete them;\n"
    "naming FOLDER says it holds pipeline outputs only",
    Action.CHECK_SITE: "test a Slurm cluster with a tiny job before a run trusts it: that an exclusive create is\n"
    "decided by the file server, how late a file shows on another node, that every node finds this\n"
    "spit-bash, and that Slurm accepts the profile's requests; a failed check stops later runs",
    Action.RELEASE: "list the Slurm reservations the runner cannot verify, which keep a run from submitting,\n"
    "and with --yes release them, deleting each one's batch so a task that starts later writes nothing",
    Action.STATUS: "say what the runner's folder holds and what needs your attention: Slurm reservations,\n"
    "the state, the last run, kept copies and leftovers; reads and changes nothing, and works\n"
    "without a DAG; exits 1 when something needs attention",
}

SUMMARY = {
    Action.PLAN: "say which jobs would run, check, skip or block",
    Action.EXPLAIN: "explain why one job runs, skips or is blocked",
    Action.RUN: "run every job that is not current or blocked",
    Action.MOVE: "move outputs to the paths the pipeline now gives",
    Action.ADOPT: "record existing outputs as current, without running",
    Action.ACCEPT_TOOLS: "accept upgraded tools without rerunning current jobs",
    Action.LOG: "list each chosen job's logs, newest first",
    Action.PRUNE: "remove old run folders, keeping current outputs' logs",
    Action.RESTORE: "put back the outputs a run replaced",
    Action.CLEAN: "list, or delete, files the DAG does not explain",
    Action.CHECK_SITE: "test a Slurm cluster before a run trusts it",
    Action.RELEASE: "release Slurm reservations the runner cannot verify",
    Action.STATUS: "say what the runner's folder holds and what needs you",
}

FOLDER_ONLY = (Action.CHECK_SITE, Action.RELEASE, Action.STATUS, Action.PRUNE, Action.RESTORE)
WHOLE = {
    Action.CHECK_SITE: "checks the site, not jobs",
    Action.PRUNE: "deletes whole run folders",
}


def _parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="spit-bash", description="Plan and run SPIT .spitdag jobs")
    try:
        release = version("spit-bash")
    except PackageNotFoundError:
        release = "(uninstalled)"
    parser.add_argument(
        "-V", "--version", action="version", version=f"%(prog)s {release}", help="print the runner version and exit"
    )
    parser.add_argument(
        "--dag-version",
        action="version",
        version=str(DAG_VERSION),
        help="print the latest .spitdag format version the runner reads and exit",
    )
    subcommands = parser.add_subparsers(required=True, metavar="COMMAND", title="commands")
    for action in Action:
        command = subcommands.add_parser(
            action.value, help=SUMMARY[action], description=HELP[action], formatter_class=argparse.RawTextHelpFormatter
        )
        command.set_defaults(action=action, command_parser=command)
        if action is Action.EXPLAIN:
            command.add_argument(
                "--job",
                type=int,
                metavar="ID",
                help="the job to explain, by the id `plan --verbose` shows; or choose it\n"
                "with --product, --entity and --stage",
            )
        if action in FOLDER_ONLY:
            command.add_argument(
                "files",
                nargs="*",
                metavar="FILE",
                help="the DAG or recipe you will run, which says where the runner's folder is;\n"
                "or name the folder with --dir",
            )
        else:
            command.add_argument("files", nargs="+", metavar="FILE", help=FILES_HELP)
        if action is Action.RELEASE:
            command.add_argument(
                "--yes",
                action="store_true",
                help="release what the listing names, on your word that none of those tasks is running unseen",
            )
        if action is Action.CLEAN:
            command.add_argument(
                "--folder",
                metavar="DIR",
                help="the folder to clean, under the dataset or output root, holding only what the\n"
                "pipeline writes (default: the output root)",
            )
            command.add_argument(
                "--yes",
                action="store_true",
                help="delete what the listing names, and forget the records of the outputs deleted",
            )
        command.add_argument(
            "--root",
            help="dataset root: required when the DAG has no root,\nand the folder `spit dag` scans for a .spit alone",
        )
        command.add_argument(
            "--spit",
            default=os.environ.get("SPIT", "spit"),
            help="the spit program, for a recipe or pipeline (default: $SPIT, else spit)",
        )
        if action in WHOLE:
            for flag in ("--entity", "--product", "--stage"):
                command.add_argument(flag, dest="unused_selection", action="append", help=argparse.SUPPRESS)
        elif action not in (Action.RELEASE, Action.STATUS):
            choose = command.add_argument_group(
                "choosing jobs",
                "Keep the jobs whose outputs match, and every job upstream of them.\n"
                "List values with commas, or repeat an option, to match any of them; different options\n"
                "must all match.",
            )
            choose.add_argument(
                "--entity",
                action="append",
                default=[],
                metavar="DIM=VALUE[,...]",
                help="outputs with any listed value per dimension, such as sub=01,02,ses=baseline",
            )
            choose.add_argument(
                "--product",
                action="append",
                default=[],
                metavar="NAME[,...]",
                help="outputs of any listed product, such as clean,mask",
            )
            choose.add_argument(
                "--stage",
                action="append",
                default=[],
                metavar="NAME[/NAME...][,...]",
                help="jobs in any listed stage, or a stage inside it, such as preprocess,register/combine",
            )
            if action in (Action.PLAN, Action.RUN):
                choose.add_argument(
                    "--no-upstream",
                    action="store_true",
                    help="keep only matching jobs and read inputs from excluded jobs as they are on disk",
                )
        command.add_argument(
            "--dir",
            metavar="DIR",
            help="the runner's folder, which holds its state and job logs (default: .spit-bash under the output root)",
        )
        if action in PLANS:
            command.add_argument("--force", action="store_true", help="rerun selected command jobs even if current")
        if action in READS:
            command.add_argument(
                "--compare",
                choices=[compare.value for compare in Compare],
                default="content",
                help="how a file counts as unchanged since its record: stat, by size and modification\n"
                "time alone, with no stop at an unchanged output and no reuse after a rename;\n"
                "content, by size and time, then by content where those differ (default);\n"
                "full, by content always, trusting no size or time",
            )
        if action in PLANS:
            command.add_argument(
                "--no-move",
                action="store_true",
                help="make again the outputs the state records at other paths, rather than planning\n"
                "to move them with `spit-bash move`; for a tool that writes its own paths into its output",
            )
        if action is Action.STATUS:
            command.add_argument(
                "--profile", metavar="FILE", help="the Slurm profile whose site check to report, as `run` takes it"
            )
        if action is Action.CHECK_SITE:
            command.add_argument(
                "--profile", metavar="FILE", help="the Slurm profile to check, as `run --executor slurm` takes it"
            )
            command.add_argument(
                "--dry", action="store_true", help="say what the check would submit and look at, and do none of it"
            )
            command.add_argument(
                "--timeout",
                type=float,
                default=300.0,
                metavar="SECONDS",
                help="how long to wait for the probe's tasks (default: 300)",
            )
            command.add_argument(
                "--enforcement",
                action="store_true",
                help="also end a job on purpose for its memory, and one for its time limit, to see that\n"
                "Slurm calls them OUT_OF_MEMORY and TIMEOUT, as retries expect; takes over a minute",
            )
        if action in PLANS:
            command.add_argument(
                "--executor",
                choices=["local", "slurm"],
                default="local",
                help="what runs the jobs: local, on this machine (default); slurm, as Slurm jobs\n"
                "this run submits and watches",
            )
            command.add_argument(
                "--profile",
                metavar="FILE",
                help="the Slurm profile, a TOML file of the cluster's account, partition, times,\n"
                "setup lines and limits (default: Slurm's own defaults)",
            )
        if action is Action.RUN:
            command.add_argument(
                "--partial",
                action="store_true",
                help="run the jobs that are not blocked (default: run nothing while any job is blocked)",
            )
            command.add_argument(
                "--bypass-verdicts",
                action="store_true",
                help="open review and screen gates for this run; artifact checks still run",
            )
        if action is Action.ADOPT:
            command.add_argument("--verbose", action="store_true", help="list every job (default: counts)")
        if action in (Action.PLAN, Action.RUN, Action.MOVE):
            command.add_argument(
                "--verbose",
                action="store_true",
                help="list every job, current ones too, and with `run` each job that did not run\n"
                "(default: counts, and a line for each cause that blocks jobs)",
            )
        if action in (Action.PLAN, Action.RUN, Action.MOVE):
            command.add_argument(
                "-q",
                "--quiet",
                action="store_true",
                help="leave out spit's notes and, with `run`, a line for each job that starts or\n"
                "finishes; failures, warnings and the summary are still printed",
            )
        if action is Action.PLAN:
            command.add_argument("--json", action="store_true", help="print the plan as JSON")
        if action is Action.RUN:
            command.add_argument(
                "--json",
                action="store_true",
                help="print the run's result as JSON: the counts, and each job's outcome, error and log",
            )
        if action is Action.RUN:
            command.add_argument(
                "-j",
                "--cores",
                type=int,
                default=4,
                metavar="CORES",
                help="cores to use: run jobs at once while the cores\nthey declare fit (default: %(default)s)",
            )
            command.add_argument(
                "--memory",
                type=_memory,
                default=_machine_memory(),
                metavar="SIZE",
                help="memory to use, as 512M or 32G: run jobs at once while\n"
                "the memory they declare fits (default: the machine's)",
            )
            command.add_argument(
                "--no-enforce-memory",
                dest="enforce_memory",
                action="store_false",
                help="let a job hold more memory than it declares, and run a job\n"
                "declaring more than --memory alone, rather than refusing it",
            )
            command.add_argument(
                "--timestamp-logs",
                action="store_true",
                help="start each line of a job's log with the date, time and UTC offset at which\n"
                "the runner received it; a tool that buffers its output may have written it earlier",
            )
            command.add_argument(
                "--remove-leftovers",
                action="store_true",
                help="delete the outputs earlier runs made for jobs the pipeline no longer has,\n"
                "where they are as those runs left them, and forget their records",
            )
            command.add_argument(
                "--ask-over",
                type=_ask_over,
                default=confirm.ASK_OVER,
                metavar="TIME",
                help="at a terminal, ask before replacing the outputs of jobs whose last run took at\n"
                "least this long, as 90s, 2m or 1h (default: 2m)",
            )
            command.add_argument(
                "--yes", action="store_true", help="replace outputs without asking, as a run without a terminal does"
            )
            command.add_argument(
                "--keep-failed",
                action="store_true",
                help="keep what a failed job's command wrote at its outputs, to debug it",
            )
            command.add_argument(
                "--no-keep-replaced",
                dest="keep_replaced",
                action="store_false",
                help="delete the outputs a job replaces, rather than keeping them in the run's folder\n"
                "for `spit-bash restore`; for pipelines whose outputs are too big to keep twice",
            )
        if action is Action.PRUNE:
            command.add_argument(
                "--keep-runs",
                type=int,
                default=5,
                metavar="N",
                help="how many of the newest run folders to keep whole (default: %(default)s)",
            )
        if action is Action.RESTORE:
            command.add_argument(
                "--run",
                required=True,
                metavar="NAME",
                help="the run whose replaced outputs to put back, by its folder's name, as `log` shows it",
            )
    job = subcommands.add_parser(
        "job",
        help="run one Slurm batch task; for Slurm, not people",
        description="Run task INDEX of the batch file BATCH, which a run with --executor slurm "
        "wrote, and write its result file.",
    )
    job.set_defaults(action=None, entry="job", command_parser=job)
    job.add_argument("batch", metavar="BATCH")
    job.add_argument("index", metavar="INDEX")
    check = subcommands.add_parser(
        "probe",
        help="run one site check task; for Slurm, not people",
        description="Run task INDEX of the site check in FOLDER, which `spit-bash check-site` "
        "made, and write what this node found there.",
    )
    check.set_defaults(action=None, entry="probe", command_parser=check)
    check.add_argument("folder", metavar="FOLDER")
    check.add_argument("index", type=int, metavar="INDEX")
    check.add_argument("--timeout", type=float, default=300.0, metavar="SECONDS")
    check.add_argument("--mode", type=probe.Mode, choices=list(probe.Mode), default=probe.Mode.CHECK)
    subcommands._choices_actions = [
        choice for choice in subcommands._choices_actions if choice.dest not in ("job", "probe")
    ]
    return parser


def _memory(text: str) -> int:
    unit = text[-1:].upper()
    number, scale = (text[:-1], UNITS[unit]) if unit in UNITS else (text, 1)
    if not (number.isascii() and number.isdigit()) or int(number) < 1:
        raise argparse.ArgumentTypeError(f"expected a size such as 512M or 32G, not {text!r}")
    return int(number) * scale


def _ask_over(text: str) -> float:
    try:
        return confirm.parse(text)
    except ValueError as exc:
        raise argparse.ArgumentTypeError(str(exc)) from exc


def _machine_memory() -> int | None:
    try:
        memory = os.sysconf("SC_PAGE_SIZE") * os.sysconf("SC_PHYS_PAGES")
    except (AttributeError, ValueError, OSError):
        return None
    return memory if memory > 0 else None


def _load(args: argparse.Namespace, prepared: tuple[str, str | None] | None = None) -> Dag:
    source, root = _read_dag(args) if prepared is None else prepared
    bypass = args.action is Action.CLEAN or getattr(args, "bypass_verdicts", False)
    dag = load_dag(io.StringIO(source), root, bypass_verdicts=bypass, runner_folder=_runner_folder(args))
    if not args.files[0].endswith(SPIT_SUFFIXES):
        changed = changed_pipeline_files(dag)
        if changed:
            print(
                f"warning: the pipeline changed since this DAG was written: {', '.join(changed)}. "
                "Run the recipe, or spit dag again.",
                file=sys.stderr,
            )
    return dag


def _read_dag(args: argparse.Namespace) -> tuple[str, str | None]:
    if not args.files[0].endswith(SPIT_SUFFIXES):
        if len(args.files) > 1:
            raise DagError(f"expected one .spitdag, got {len(args.files)} files")
        return (
            sys.stdin.read() if args.files[0] == "-" else Path(args.files[0]).read_text(encoding="utf-8"),
            args.root,
        )

    scan = args.root is not None and args.files[0].endswith(".spit") and len(args.files) == 1
    command = [args.spit, "dag", *args.files]
    if scan:
        command += ["--root", args.root]
    try:
        quiet = getattr(args, "quiet", False)
        result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE if quiet else None, text=True)
    except OSError as exc:
        raise DagError(
            f"cannot run `{args.spit}`: {exc.strerror}; put spit on PATH, or pass --spit or set SPIT"
        ) from exc
    if quiet:
        for line in result.stderr.splitlines():
            if result.returncode != 0 or not line.startswith("note: "):
                print(line, file=sys.stderr)
    if result.returncode != 0:
        raise DagError(
            f"nothing was planned or run: `spit dag` stopped with status {result.returncode}, for the reasons above"
        )
    return result.stdout, None if scan else args.root


def _runner_folder(args: argparse.Namespace) -> Path | None:
    folder = getattr(args, "dir", None)
    return Path(folder).expanduser().resolve() if folder else None


def _current_reviews(
    source: tuple[str, str | None],
    dag: Dag,
    state: Store,
    force: ForceSelection,
    compare: Compare,
    runner_folder: Path | None = None,
    move_files: bool = False,
) -> Dag:
    if move_files and force is False and compare is not Compare.STAT:
        recorded = dict(state.jobs)
        state.assume(relabel(dag, state.jobs, dag))
        try:
            return _reviews_after_moves(source, dag, state, compare, runner_folder)
        finally:
            state.jobs.clear()
            state.jobs.update(recorded)
    return _reviews_after_moves(source, dag, state, compare, runner_folder, force=force, move_files=move_files)


def _reviews_after_moves(
    source: tuple[str, str | None],
    dag: Dag,
    state: Store,
    compare: Compare,
    runner_folder: Path | None,
    *,
    force: ForceSelection = False,
    move_files: bool = True,
) -> Dag:
    wire, root = source
    moved: dict[str, str] = {}
    while move_files and force is False:
        found = {
            new: old
            for decision in plan(dag, state, force, compare, True)
            if decision.status is Status.PLACE and decision.placement is not None
            for old, new in decision.placement.moves
        }
        if found.keys() <= moved.keys():
            break
        moved.update(found)
        dag = load_dag(io.StringIO(wire), root, runner_folder=runner_folder, moved=moved)
    everything = dag
    stale: frozenset[int] = frozenset()
    while dag.review_makers:
        needed = set(dag.review_makers)
        for job in reversed(dag.jobs):
            if job.id in needed:
                needed.update(job.depends_on)
        ancestors = replace(dag, jobs=tuple(job for job in dag.jobs if job.id in needed))
        current = {
            decision.job.id
            for decision in plan(ancestors, state, force, compare, bool(moved), claimed_dag=everything)
            if decision.status in (Status.SKIP, Status.PLACE)
        }
        out_of_date = dag.review_makers - current
        if not out_of_date:
            break
        stale |= out_of_date
        dag = load_dag(io.StringIO(wire), root, stale_review_makers=stale, runner_folder=runner_folder, moved=moved)
    return dag


def _check_site(args: argparse.Namespace, parser: argparse.ArgumentParser) -> int:
    if not math.isfinite(args.timeout) or args.timeout <= 0:
        parser.error("--timeout must be finite and above 0")
    try:
        layout = _folder(args, parser)
        profile = load_profile(Path(args.profile).expanduser() if args.profile else None)
        if args.dry:
            probes = site.folder(layout) / "probe-DATE-PID"
            for line in site.plan_lines(profile, probes, args.timeout, args.enforcement):
                print(line)
            return 0
        set_up_path(profile)

        async def probe_site() -> site.Report:
            task = asyncio.current_task()
            assert task is not None, "site check runs in an asyncio task"
            loop = asyncio.get_running_loop()
            loop.add_signal_handler(signal.SIGTERM, task.cancel)
            try:
                return await site.check(
                    profile,
                    layout,
                    args.timeout,
                    enforcement=args.enforcement,
                    say=lambda line: print(line, file=sys.stderr),
                )
            finally:
                loop.remove_signal_handler(signal.SIGTERM)

        report = asyncio.run(probe_site())
    except (DagError, OSError) as exc:
        print(f"error: {_message(exc)}", file=sys.stderr)
        return 2
    for line in site.lines(report):
        print(line)
    return 1 if report.failed else 0


def _release(args: argparse.Namespace, parser: argparse.ArgumentParser) -> int:
    try:
        return release.release(_folder(args, parser), args.yes)
    except (DagError, OSError) as exc:
        print(f"error: {_message(exc)}", file=sys.stderr)
        return 2


def _status(args: argparse.Namespace, parser: argparse.ArgumentParser) -> int:
    dag = None
    failure = None
    try:
        profile = load_profile(Path(args.profile).expanduser()) if args.profile else None
        if args.files:
            try:
                dag = _load(args)
            except DagError as exc:
                if not args.dir:
                    raise DagError(f"{exc}; name the runner's folder with --dir to see the rest") from exc
                failure = str(exc)
        layout = Layout(Path(args.dir).expanduser().resolve()) if args.dir else _folder(args, parser, dag)
        found = status_report.sections(layout, dag, failure, profile)
    except (DagError, OSError) as exc:
        print(f"error: {_message(exc)}", file=sys.stderr)
        return 2
    for line in status_report.text(found):
        print(line)
    return 1 if any(section.attention for section in found) else 0


def _folder(args: argparse.Namespace, parser: argparse.ArgumentParser, dag: Dag | None = None) -> Layout:
    if args.dir:
        return Layout(Path(args.dir).expanduser().resolve())
    if dag is not None:
        return dag.layout
    if args.files:
        return _load(args).layout
    parser.error("name the runner's folder with --dir, or the DAG or recipe you will run")


def _selection(args: argparse.Namespace) -> Selection:
    try:
        return Selection(
            entities=tuple(parse_entities(text) for text in args.entity),
            products=tuple(name for text in args.product for name in parse_products(text)),
            stages=tuple(stage for text in args.stage for stage in parse_stages(text)),
        )
    except ValueError as exc:
        raise DagError(str(exc)) from exc


def _explained_job(args: argparse.Namespace, selected: Selected) -> int:
    if args.job is not None:
        return int(args.job)
    ids = sorted(selected.matched_ids)
    if len(ids) == 1:
        return ids[0]
    if not (args.entity or args.product or args.stage):
        raise DagError("name the job to explain with --job ID, or choose it with --product, --entity and --stage")
    if not ids:
        raise DagError("no job matches; `plan --verbose` lists every job with its id")
    shown = ", ".join(str(job) for job in ids[:8]) + (", …" if len(ids) > 8 else "")
    raise DagError(f"{len(ids)} jobs match ({shown}): choose one with --job ID, or match fewer")


def _planning_command(args: argparse.Namespace, selected: Selected, run: runs.Run | None) -> PlanningCommand:
    planning = PlanningOptions(
        compare=Compare(args.compare),
        forced=selected.matched_ids if getattr(args, "force", False) else False,
        move_files=not getattr(args, "no_move", False),
        no_upstream=getattr(args, "no_upstream", False),
        slurm=getattr(args, "executor", "local") == "slurm",
        profile=Path(args.profile) if getattr(args, "profile", None) else None,
    )
    if args.action is Action.PLAN:
        return PlanCommand(planning, args.verbose, args.json)
    if args.action is Action.EXPLAIN:
        return ExplainCommand(planning, _explained_job(args, selected))
    assert args.action in (Action.RUN, Action.MOVE) and run is not None, "a run or move has its run folder"
    if args.action is Action.MOVE:
        return RunCommand(
            planning=planning,
            options=Options(
                run=run,
                cores=1,
                memory=_machine_memory(),
                compare=planning.compare,
                keep_failed=False,
                enforce_memory=False,
                timestamp_logs=False,
                keep_replaced=True,
            ),
            verbose=args.verbose,
            partial=False,
            bypass_verdicts=False,
            remove_leftovers=False,
            confirm_replacements=False,
            ask_over=0.0,
            quiet=args.quiet,
            moves_only=True,
        )
    return RunCommand(
        planning=planning,
        options=Options(
            run=run,
            cores=args.cores,
            memory=args.memory,
            compare=planning.compare,
            keep_failed=args.keep_failed,
            enforce_memory=args.enforce_memory,
            timestamp_logs=args.timestamp_logs,
            keep_replaced=args.keep_replaced,
        ),
        verbose=args.verbose,
        partial=args.partial,
        bypass_verdicts=args.bypass_verdicts,
        remove_leftovers=args.remove_leftovers,
        confirm_replacements=not args.yes and args.files[0] != "-",
        ask_over=args.ask_over,
        quiet=args.quiet,
        json=args.json,
    )


def _clean(args: argparse.Namespace, dag: Dag, selection: Selection, layout: Layout, state: Store) -> int:
    if selection:
        raise DagError(
            "clean takes the whole DAG: jobs left out by --entity, --product or --stage "
            "would make their outputs look like strays"
        )
    named = args.folder if args.folder is not None else str(dag.outputs)
    folder = Path(named).expanduser().resolve()
    if not folder.is_dir():
        raise DagError(f"{named} is not a folder")
    kept = (
        layout.folder,
        *(Path(name).resolve() for name in args.files if name != "-"),
        *(path for _, path, _ in dag.pipeline_files),
    )
    found = clean.strays(dag, folder, kept)
    shown = dag.outputs if folder.is_relative_to(dag.outputs) else dag.root
    for line in clean.lines(found, folder, shown, args.yes, named):
        print(line)
    if not args.yes:
        return 0
    failures, forgotten = clean.remove(dag, found, state.jobs)
    state.apply(forgotten)
    for failure in failures:
        print(f"could not delete {failure}", file=sys.stderr)
    return 1 if failures else 0


def _runs(args: argparse.Namespace, parser: argparse.ArgumentParser) -> int:
    if args.action is Action.PRUNE and args.keep_runs < 0:
        parser.error("--keep-runs must be at least 0")
    state: Store | None = None
    try:
        selection = _selection(args) if args.action is Action.RESTORE else Selection()
        if selection and not args.files:
            raise DagError("choosing the jobs to restore needs the DAG or recipe that has them")
        dag = _load(args) if selection or (args.files and not args.dir) else None
        layout = _folder(args, parser, dag)
        if not layout.folder.is_dir():
            raise DagError(f"no runner's folder at {layout.folder}")
        state = Store(layout.state, write=True)
        if args.action is Action.PRUNE:
            pruned = runs.prune(layout.runs, args.keep_runs, state.jobs)
            print(run_text.pruned_line(pruned, len(runs.history(layout.runs))), file=sys.stderr)
            return 0
        source = layout.runs / args.run
        if not source.is_dir():
            raise DagError(f"no run {args.run} under {layout.runs}; `spit-bash log` names the runs")
        keys = None
        if dag is not None and selection:
            selected = select(dag, selection)
            keys = {job.work.key for job in selected.dag.jobs if job.id in selected.matched_ids}
        undo = runs.start(layout.runs, runs.stamp())
        restored = runs.restore(runs.Run(source), undo, state, keys)
        for line in run_text.restore_lines(restored, undo):
            print(line, file=sys.stderr)
        if any(each.kept for each in restored):
            runs.finish(undo, runs.Ending.RESTORED, {"from": args.run, "jobs": len(restored)})
        else:
            undo.folder.rmdir()
        return 0
    except (DagError, OSError) as exc:
        print(f"error: {_message(exc)}", file=sys.stderr)
        return 2
    finally:
        if state is not None:
            state.close()


def _unrecognized(extras: list[str], command: argparse.ArgumentParser) -> str:
    known = [option for action in command._actions for option in action.option_strings]
    words = []
    for extra in extras:
        name = extra.split("=", 1)[0]
        if name == "--dry-run":
            words.append(f"`{extra}`; `spit-bash plan` shows what `run` would do")
        elif name.startswith("-") and (close := difflib.get_close_matches(name, known, n=1)):
            words.append(f"`{extra}`; did you mean `{close[0]}`?")
        else:
            words.append(f"`{extra}`")
    return f"unrecognized argument {', '.join(words)}"


def _message(exc: BaseException) -> str:
    if isinstance(exc, OSError) and exc.filename is not None and exc.strerror:
        return f"{exc.filename}: {exc.strerror}"
    return str(exc)


def main(argv: list[str] | None = None) -> int:
    top = _parser()
    args, extras = top.parse_known_args(argv)
    parser: argparse.ArgumentParser = args.command_parser
    if extras:
        parser.error(_unrecognized(extras, parser))
    if args.action is None:
        if args.entry == "probe":
            return probe.main(Path(args.folder), args.index, args.timeout, args.mode)
        return node.main(args.batch, args.index)
    if args.action in WHOLE and args.unused_selection:
        parser.error(f"{args.action.value} {WHOLE[args.action]}, so it takes no --entity, --product or --stage")
    if args.action is Action.CHECK_SITE:
        return _check_site(args, parser)
    if args.action is Action.RELEASE:
        return _release(args, parser)
    if args.action is Action.STATUS:
        return _status(args, parser)
    if args.action in (Action.PRUNE, Action.RESTORE):
        return _runs(args, parser)
    if args.action is Action.RUN and args.cores < 1:
        parser.error("-j/--cores must be at least 1")
    state: Store | None = None
    try:
        selection = _selection(args)
        source = _read_dag(args) if args.action in READS else None
        everything = _load(args, source)
        no_upstream = getattr(args, "no_upstream", False)
        selected = select(everything, selection, no_upstream=no_upstream)
        layout = Layout(Path(args.dir).expanduser().resolve()) if args.dir else everything.layout
        writes_state = args.action in (Action.RUN, Action.MOVE, Action.ADOPT, Action.ACCEPT_TOOLS) or (
            args.action is Action.CLEAN and args.yes
        )
        state = Store(layout.state, write=writes_state)
        moving = not getattr(args, "no_move", False) and args.action in READS and bool(everything.reviews)
        if source is not None and (everything.review_makers or moving):
            force = selected.matched_ids if getattr(args, "force", False) else False
            current = _current_reviews(
                source,
                everything,
                state,
                force,
                Compare(args.compare),
                _runner_folder(args),
                moving,
            )
            if current is not everything:
                everything = current
                selected = select(everything, selection, no_upstream=no_upstream)
        total = len(everything.jobs) + len(everything.gated)
        dag = selected.dag
        if selection:
            needed = f", and {selected.needed} they need" if selected.needed else ""
            print(f"chose {selected.matched} of {total} jobs{needed}", file=sys.stderr)
        if dag.gated:
            held = sum(job.status is Admission.HELD for job in dag.gated)
            print(f"gates held {held} job(s); {len(dag.gated) - held} job(s) not required", file=sys.stderr)
        if dag.left_out:
            print(f"partial DAG: {len(dag.left_out)} output(s) left out", file=sys.stderr)

        if args.action is Action.ACCEPT_TOOLS:
            accepted = accept_tools(dag, state)
            if dag.tools:
                tools.save(layout.tools, dag.tools)
            print(
                f"recorded the tools as they are now for {accepted} job{'' if accepted == 1 else 's'}", file=sys.stderr
            )
            return 0
        if args.action in READS:
            for line in tools.change_lines(tools.saved(layout.tools), dag.tools):
                print(line, file=sys.stderr)
        if args.action is Action.ADOPT:
            adoptions = adopt(dag, state)
            for line in adoption_lines(adoptions, args.verbose):
                print(line)
            return 0
        if args.action is Action.LOG:
            jobs = [job for job in dag.jobs if not selection or job.id in selected.matched_ids]
            for line in run_text.log_lines(dag, jobs, runs.history(layout.runs), state.jobs):
                print(line)
            return 0
        if args.action is Action.CLEAN:
            return _clean(args, dag, selection, layout, state)

        with contextlib.ExitStack() as stack:
            run = None
            if args.action in (Action.RUN, Action.MOVE):
                run = runs.start(layout.runs, runs.stamp())
                stack.enter_context(runs.Recording(run))
            command = _planning_command(args, selected, run)
            if isinstance(command, RunCommand) and source is not None and everything.reviews:
                reviewed = source
                folder = _runner_folder(args)
                force = selected.matched_ids if getattr(args, "force", False) else False
                compare = Compare(args.compare)
                command = replace(
                    command,
                    refresh=lambda: _current_reviews(
                        reviewed,
                        load_dag(io.StringIO(reviewed[0]), reviewed[1], runner_folder=folder),
                        state,
                        force,
                        compare,
                        folder,
                    ),
                )
            return plan_or_run(command, dag, everything, selection, state, layout)
    except (DagError, OSError) as exc:
        print(f"error: {_message(exc)}", file=sys.stderr)
        return 2
    finally:
        if state is not None:
            state.close()


if __name__ == "__main__":
    raise SystemExit(main())
