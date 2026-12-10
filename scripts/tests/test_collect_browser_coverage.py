"""Run scripts/collect_browser_coverage.sh against a stand-in `dart`.

The pipeline tests check the script's text; these run it. A stand-in `dart`
on PATH records the arguments it was given and writes the LCOV trace Chrome
would, so the script's own behaviour is tested without Chrome or Flutter.
"""
import os
import pathlib
import shutil
import subprocess
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "scripts/collect_browser_coverage.sh"

# Writes the trace to --coverage-path with absolute SF: paths, as Chrome
# does, records its arguments, and exits with $FAKE_DART_EXIT.
FAKE_DART = r"""#!/usr/bin/env bash
printf '%s\n' "$@" > dart_args.txt
for arg in "$@"; do
  case "$arg" in
    --coverage-path=*) out="${arg#--coverage-path=}" ;;
  esac
done
mkdir -p "$(dirname "$out")"
printf 'SF:%s/lib/a.dart\nDA:1,1\nend_of_record\nSF:/elsewhere/lib/b.dart\nDA:1,0\nend_of_record\n' "$PWD" > "$out"
exit "${FAKE_DART_EXIT:-0}"
"""

BASH = shutil.which("bash")


@unittest.skipIf(BASH is None, "the collector is a bash script")
class CollectBrowserCoverageTest(unittest.TestCase):
    def setUp(self):
        self.repo = pathlib.Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.repo, True)
        bin_dir = self.repo / "fake-bin"
        bin_dir.mkdir()
        dart = bin_dir / "dart"
        dart.write_text(FAKE_DART, newline="\n")
        dart.chmod(0o755)
        self.env = {**os.environ, "PATH": f"{bin_dir}{os.pathsep}{os.environ['PATH']}"}

    def collect(self, *args, dart_exit=0):
        env = {**self.env, "FAKE_DART_EXIT": str(dart_exit)}
        return subprocess.run(
            [BASH, str(SCRIPT), *args],
            cwd=self.repo,
            env=env,
            capture_output=True,
            text=True,
        )

    def dart_args(self):
        return (self.repo / "dart_args.txt").read_text().splitlines()

    def test_writes_to_the_path_it_is_given(self):
        result = self.collect("custom/browser.info")

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("--coverage-path=custom/browser.info", self.dart_args())
        self.assertTrue((self.repo / "custom/browser.info").is_file())

    def test_defaults_to_the_path_sonar_reads(self):
        result = self.collect()

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("--coverage-path=coverage/browser.lcov.info", self.dart_args())

    def test_runs_the_suites_one_at_a_time_in_chrome(self):
        self.collect()

        args = self.dart_args()
        self.assertEqual(args[:4], ["run", "test", "--platform", "chrome"])
        self.assertIn("--concurrency=1", args)

    def test_makes_the_repository_paths_relative_and_leaves_others(self):
        self.collect("out.info")

        lines = (self.repo / "out.info").read_text().splitlines()
        self.assertIn("SF:lib/a.dart", lines)
        # Only this checkout's prefix is stripped; any other path is left for
        # Sonar to reject rather than silently rewritten.
        self.assertIn("SF:/elsewhere/lib/b.dart", lines)

    def test_fails_when_the_tests_fail(self):
        result = self.collect("out.info", dart_exit=1)

        # set -e stops before the path rewrite, so the job fails instead of
        # handing Sonar a partial trace.
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("SF:", (self.repo / "out.info").read_text())
        self.assertNotIn("SF:lib/a.dart", (self.repo / "out.info").read_text())


if __name__ == "__main__":
    unittest.main()
