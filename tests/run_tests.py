#!/usr/bin/env python3
"""Portable stdlib test suite for agent-config (Linux and macOS, zero extra deps)."""
import http.server
import json
import os
import shutil
import socketserver
import stat
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BIN = ROOT / "bin"
HOOK = ROOT / "hooks" / "agt-guard-bash"
INSTALL = ROOT / "install.sh"


def run_cmd(args, *, cwd=None, env=None, stdin_text=None, timeout=30):
    merged_env = os.environ.copy()
    if env:
        merged_env.update(env)
    return subprocess.run(
        args,
        cwd=str(cwd) if cwd else None,
        env=merged_env,
        input=stdin_text,
        capture_output=True,
        text=True,
        timeout=timeout,
        check=False,
    )


class TestAgtDispatch(unittest.TestCase):
    def test_list_version_help_and_dispatch(self):
        r = run_cmd([str(BIN / "agt")])
        self.assertEqual(r.returncode, 0)
        self.assertIn("agt-fetch", r.stdout)
        self.assertIn("agt-stamp", r.stdout)
        self.assertIn("agt-pwait", r.stdout)
        self.assertIn("agt-init", r.stdout)

        r_ver = run_cmd([str(BIN / "agt"), "-V"])
        self.assertEqual(r_ver.returncode, 0)
        self.assertTrue(r_ver.stdout.startswith("agt "))

        r_help = run_cmd([str(BIN / "agt"), "--help"])
        self.assertEqual(r_help.returncode, 0)
        self.assertIn("agt-guard-bash", r_help.stdout)

        r_disp = run_cmd([str(BIN / "agt"), "stamp", "--help"])
        self.assertEqual(r_disp.returncode, 0)
        self.assertIn("usage: agt-stamp", r_disp.stdout)

        r_bad = run_cmd([str(BIN / "agt"), "nope"])
        self.assertEqual(r_bad.returncode, 2)

        r_opt = run_cmd([str(BIN / "agt"), "--bogus"])
        self.assertEqual(r_opt.returncode, 2)

    def test_all_tools_help_and_bad_opt(self):
        for tool in ("agt-fetch", "agt-init", "agt-pwait", "agt-stamp"):
            r = run_cmd([str(BIN / tool), "--help"])
            self.assertEqual(r.returncode, 0, tool)
            self.assertIn(f"usage: {tool}", r.stdout)
            r_bad = run_cmd([str(BIN / tool), "--no-such-opt"])
            self.assertEqual(r_bad.returncode, 2, tool)


class TestAgtStamp(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="test-stamp-"))

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_add_update_prepend_cap_and_frontmatter(self):
        doc = self.tmp / "doc.md"
        doc.write_text("# Hello\nBody", encoding="utf-8")  # intentionally no trailing newline
        os.chmod(doc, 0o640)

        r1 = run_cmd([str(BIN / "agt-stamp"), "-m", "model-a", str(doc)])
        self.assertEqual(r1.returncode, 0)
        self.assertIn("add", r1.stdout)
        lines1 = doc.read_text(encoding="utf-8").splitlines()
        self.assertTrue(lines1[0].startswith("<!-- edited "))
        self.assertTrue(lines1[0].endswith(" model-a -->"))
        self.assertEqual(lines1[1], "# Hello")
        self.assertFalse(doc.read_text(encoding="utf-8").endswith("\n"))
        self.assertEqual(stat.S_IMODE(doc.stat().st_mode), 0o640)

        # Same day, same model -> update in place
        r2 = run_cmd([str(BIN / "agt-stamp"), "-m", "model-a", str(doc)])
        self.assertEqual(r2.returncode, 0)
        self.assertIn("update", r2.stdout)
        lines2 = doc.read_text(encoding="utf-8").splitlines()
        self.assertEqual(len([l for l in lines2 if l.startswith("<!-- edited ")]), 1)

        # Different model -> prepend newest first
        r3 = run_cmd([str(BIN / "agt-stamp"), "-m", "model-b", str(doc)])
        self.assertEqual(r3.returncode, 0)
        self.assertIn("add", r3.stdout)
        lines3 = doc.read_text(encoding="utf-8").splitlines()
        self.assertTrue(lines3[0].endswith(" model-b -->"))
        self.assertTrue(lines3[1].endswith(" model-a -->"))

        # Cap at 10 stamps
        for i in range(12):
            run_cmd([str(BIN / "agt-stamp"), "-m", f"m{i}", str(doc)])
        stamps = [l for l in doc.read_text(encoding="utf-8").splitlines() if l.startswith("<!-- edited ")]
        self.assertEqual(len(stamps), 10)
        self.assertTrue(stamps[0].endswith(" m11 -->"))

        # Front matter preservation
        fm_doc = self.tmp / "skill.md"
        fm_doc.write_text("---\nname: demo\n---\n# Body\n", encoding="utf-8")
        r_fm = run_cmd([str(BIN / "agt-stamp"), "-m", "model-a", str(fm_doc)])
        self.assertEqual(r_fm.returncode, 0)
        fm_lines = fm_doc.read_text(encoding="utf-8").splitlines()
        self.assertEqual(fm_lines[:3], ["---", "name: demo", "---"])
        self.assertTrue(fm_lines[3].startswith("<!-- edited "))

        # Symlink target updated without replacing symlink
        link = self.tmp / "link.md"
        link.symlink_to(fm_doc)
        r_lnk = run_cmd([str(BIN / "agt-stamp"), "-m", "model-c", str(link)])
        self.assertEqual(r_lnk.returncode, 0)
        self.assertTrue(link.is_symlink())
        self.assertTrue(fm_doc.read_text(encoding="utf-8").splitlines()[3].endswith(" model-c -->"))

    def test_validation_and_missing_file(self):
        good = self.tmp / "good.md"
        good.write_text("hi\n", encoding="utf-8")
        self.assertEqual(run_cmd([str(BIN / "agt-stamp"), "-m", "bad model", str(good)]).returncode, 2)
        self.assertEqual(run_cmd([str(BIN / "agt-stamp"), "-m", "bad--m", str(good)]).returncode, 2)

        r = run_cmd([str(BIN / "agt-stamp"), "-m", "m1", str(self.tmp / "missing.md"), str(good)])
        self.assertEqual(r.returncode, 1)
        self.assertTrue(good.read_text(encoding="utf-8").startswith("<!-- edited "))


class TestAgtPwait(unittest.TestCase):
    def test_wait_pid_and_timeout(self):
        proc = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(0.4)"])
        try:
            r = run_cmd([str(BIN / "agt-pwait"), "-i", "0.1", "-t", "5", "-p", str(proc.pid)])
            self.assertEqual(r.returncode, 0)
        finally:
            proc.wait()

        long_proc = subprocess.Popen([sys.executable, "-c", "import time; time.sleep(10)"])
        try:
            r = run_cmd([str(BIN / "agt-pwait"), "-i", "0.1", "-t", "1", "-p", str(long_proc.pid)])
            self.assertEqual(r.returncode, 124)
            self.assertIn(str(long_proc.pid), r.stderr)
        finally:
            long_proc.terminate()
            long_proc.wait()

    def test_regex_self_match_safe(self):
        token = f"agt_pwait_unique_token_{os.getpid()}"
        # No matching process: invoking agt-pwait -f TOKEN inside a shell whose command line
        # contains TOKEN must still exit 0 immediately (never self-match).
        r = run_cmd(
            ["/bin/sh", "-c", f"'{BIN / 'agt-pwait'}' -i 0.1 -t 2 -f '{token}'"],
            timeout=10,
        )
        self.assertEqual(r.returncode, 0, r.stderr)

        # Matching short-lived child: waits for it, then exits 0
        proc = subprocess.Popen([sys.executable, "-c", f"import time; '{token}'; time.sleep(0.4)"])
        try:
            t0 = time.monotonic()
            r2 = run_cmd([str(BIN / "agt-pwait"), "-i", "0.1", "-t", "5", "-f", token])
            dt = time.monotonic() - t0
            self.assertEqual(r2.returncode, 0, r2.stderr)
            self.assertGreaterEqual(dt, 0.25)
        finally:
            proc.wait()


class _FetchHandler(http.server.BaseHTTPRequestHandler):
    def log_message(self, format, *args):
        return

    def do_GET(self):
        if self.path == "/article.html":
            words = " ".join(f"compiler{i}" for i in range(180))
            body = (
                f"<html><head><title>Compiler Notes</title><script>var x=1;</script></head>"
                f"<body><nav>menu</nav><h1>Main Heading</h1><p>{words}</p>"
                f"<p>See <a href='https://example.org/spec'>the spec</a>.</p></body></html>"
            ).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.end_headers()
            self.wfile.write(body)
        elif self.path == "/article-dup.html":
            # Same content as /article.html
            self.path = "/article.html"
            self.do_GET()
        elif self.path == "/wall.html":
            body = b"<html><head><title>Blocked</title></head><body><p>Please verify you are human to continue.</p></body></html>"
            self.send_response(200)
            self.send_header("Content-Type", "text/html")
            self.end_headers()
            self.wfile.write(body)
        elif self.path == "/plain.txt":
            body = b"# Plain Markdown\nHello world\n"
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.end_headers()
            self.wfile.write(body)
        elif self.path == "/blob.dat":
            body = b"\x00\x01\x02\x03binarydata"
            self.send_response(200)
            self.send_header("Content-Type", "application/octet-stream")
            self.end_headers()
            self.wfile.write(body)
        else:
            self.send_response(404)
            self.end_headers()


class _ReusableTCPServer(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True


class TestAgtFetch(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.server = _ReusableTCPServer(("127.0.0.1", 0), _FetchHandler)
        cls.port = cls.server.server_address[1]
        cls.thread = threading.Thread(target=cls.server.serve_forever, daemon=True)
        cls.thread.start()
        cls.base = f"http://127.0.0.1:{cls.port}"

    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown()
        cls.server.server_close()

    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="test-fetch-"))

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_html_fallback_dedup_force_and_keep(self):
        sdir = self.tmp / "sources"
        url = f"{self.base}/article.html"
        # Force stdlib HTML-to-markdown fallback so it works with zero pandoc
        r1 = run_cmd(
            [str(BIN / "agt-fetch"), "-d", str(sdir), "-n", "comp", "-k", url],
            env={"AGT_FETCH_NO_PANDOC": "1"},
        )
        self.assertEqual(r1.returncode, 0, r1.stderr)
        out_md = Path(r1.stdout.strip())
        self.assertEqual(out_md, sdir / "comp.md")
        self.assertTrue((sdir / "comp.raw.html").is_file())
        content = out_md.read_text(encoding="utf-8")
        self.assertIn('title: "Compiler Notes"', content)
        self.assertIn("# Main Heading", content)
        self.assertIn("[the spec](https://example.org/spec)", content)
        self.assertNotIn("var x=1", content)
        self.assertNotIn("WARNING", r1.stderr)

        # Duplicate URL -> returns existing without refetching
        r2 = run_cmd([str(BIN / "agt-fetch"), "-d", str(sdir), url], env={"AGT_FETCH_NO_PANDOC": "1"})
        self.assertEqual(r2.returncode, 0)
        self.assertEqual(r2.stdout.strip(), str(sdir / "comp.md"))
        self.assertIn("already saved", r2.stderr)

        # Different URL, identical content -> deduplicates by SHA-256
        r3 = run_cmd(
            [str(BIN / "agt-fetch"), "-d", str(sdir), f"{self.base}/article-dup.html"],
            env={"AGT_FETCH_NO_PANDOC": "1"},
        )
        self.assertEqual(r3.returncode, 0)
        self.assertEqual(r3.stdout.strip(), str(sdir / "comp.md"))
        self.assertIn("identical content", r3.stderr)

        # Force refetch overwrites
        r4 = run_cmd(
            [str(BIN / "agt-fetch"), "-d", str(sdir), "-f", url],
            env={"AGT_FETCH_NO_PANDOC": "1"},
        )
        self.assertEqual(r4.returncode, 0)
        self.assertEqual(r4.stdout.strip(), str(sdir / "comp.md"))

    def test_warnings_plain_binary_and_404(self):
        sdir = self.tmp / "sources"
        r_wall = run_cmd(
            [str(BIN / "agt-fetch"), "-d", str(sdir), f"{self.base}/wall.html"],
            env={"AGT_FETCH_NO_PANDOC": "1"},
        )
        self.assertEqual(r_wall.returncode, 0)
        self.assertIn("WARNING", r_wall.stderr)
        self.assertIn("bot check", r_wall.stderr)

        r_txt = run_cmd([str(BIN / "agt-fetch"), "-d", str(sdir), f"{self.base}/plain.txt"])
        self.assertEqual(r_txt.returncode, 0)
        self.assertIn("Hello world", Path(r_txt.stdout.strip()).read_text(encoding="utf-8"))

        r_bin = run_cmd([str(BIN / "agt-fetch"), "-d", str(sdir), "-n", "blob", f"{self.base}/blob.dat"])
        self.assertEqual(r_bin.returncode, 0)
        self.assertTrue((sdir / "blob.dat").is_file())
        self.assertIn("binary content", (sdir / "blob.md").read_text(encoding="utf-8"))

        r_404 = run_cmd([str(BIN / "agt-fetch"), "-d", str(sdir), f"{self.base}/missing"])
        self.assertEqual(r_404.returncode, 1)
        self.assertIn("HTTP 404", r_404.stderr)

    def test_parallel_fetch_and_optional_pandoc(self):
        sdir = self.tmp / "parallel"
        url = f"{self.base}/article.html"
        # Two simultaneous fetches of the same URL must share index.tsv safely
        p1 = subprocess.Popen(
            [str(BIN / "agt-fetch"), "-d", str(sdir), url],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        p2 = subprocess.Popen(
            [str(BIN / "agt-fetch"), "-d", str(sdir), url],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        o1, e1 = p1.communicate(timeout=15)
        o2, e2 = p2.communicate(timeout=15)
        self.assertEqual(p1.returncode, 0, e1)
        self.assertEqual(p2.returncode, 0, e2)
        self.assertEqual(o1.strip(), o2.strip())
        rows = (sdir / "index.tsv").read_text(encoding="utf-8").splitlines()
        self.assertEqual(len(rows), 2)  # header + 1 saved entry


class TestAgtInit(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp(prefix="test-init-"))
        self.git_env = {
            "GIT_AUTHOR_NAME": "t",
            "GIT_AUTHOR_EMAIL": "t@t",
            "GIT_COMMITTER_NAME": "t",
            "GIT_COMMITTER_EMAIL": "t@t",
        }

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def test_research_workspace(self):
        ws = self.tmp / "study"
        r1 = run_cmd([str(BIN / "agt-init"), "research", str(ws)])
        self.assertEqual(r1.returncode, 0, r1.stderr)
        self.assertTrue((ws / "sources" / "index.tsv").is_file())
        self.assertTrue((ws / "notes" / "findings.md").is_file())

        # Never overwrites existing notes
        (ws / "notes" / "findings.md").write_text("custom\n", encoding="utf-8")
        r2 = run_cmd([str(BIN / "agt-init"), "research", str(ws)])
        self.assertEqual(r2.returncode, 0)
        self.assertEqual((ws / "notes" / "findings.md").read_text(encoding="utf-8"), "custom\n")

    def test_private_workspace_plain_git_and_refusals(self):
        repo = self.tmp / "repo"
        repo.mkdir()
        run_cmd(["git", "init", "-q", "-b", "main"], cwd=repo, env=self.git_env)
        (repo / "a.txt").write_text("hi\n", encoding="utf-8")
        run_cmd(["git", "add", "a.txt"], cwd=repo, env=self.git_env)
        run_cmd(["git", "commit", "-qm", "init"], cwd=repo, env=self.git_env)

        # Default private/ initializes embedded local git repo (no remote)
        r = run_cmd([str(BIN / "agt-init"), "private", str(repo)])
        self.assertEqual(r.returncode, 0, r.stderr)
        exclude = (repo / ".git" / "info" / "exclude").read_text(encoding="utf-8")
        self.assertIn("/private", exclude)
        self.assertIn("/HANDOFF.md", exclude)
        self.assertTrue((repo / "private" / "sources" / "index.tsv").is_file())
        self.assertTrue((repo / "private" / "notes").is_dir())
        self.assertTrue((repo / "private" / "README.md").is_file())
        self.assertTrue((repo / "private" / "AGENTS.md").is_file())
        self.assertTrue((repo / "private" / ".git").is_dir())
        self.assertTrue((repo / "private" / ".gitignore").is_file())

        # Re-running is idempotent and preserves existing edits
        (repo / "private" / "README.md").write_text("custom\n", encoding="utf-8")
        r_again = run_cmd([str(BIN / "agt-init"), "private", str(repo)])
        self.assertEqual(r_again.returncode, 0, r_again.stderr)
        self.assertEqual((repo / "private" / "README.md").read_text(encoding="utf-8"), "custom\n")

        # --no-git skips git init in a separate repo
        repo2 = self.tmp / "repo2"
        repo2.mkdir()
        run_cmd(["git", "init", "-q", "-b", "main"], cwd=repo2, env=self.git_env)
        r_nogit = run_cmd([str(BIN / "agt-init"), "private", str(repo2), "--no-git"])
        self.assertEqual(r_nogit.returncode, 0, r_nogit.stderr)
        self.assertFalse((repo2 / "private" / ".git").exists())

        # Refuses inside private/ itself
        r_in = run_cmd([str(BIN / "agt-init"), "private", str(repo / "private")])
        self.assertEqual(r_in.returncode, 1)

        # Refuses in a linked worktree
        wt = self.tmp / "wt"
        run_cmd(["git", "worktree", "add", "-q", "-b", "feat", str(wt)], cwd=repo, env=self.git_env)
        r_wt = run_cmd([str(BIN / "agt-init"), "private", str(wt)])
        self.assertEqual(r_wt.returncode, 1)
        self.assertIn("linked worktree", r_wt.stderr)

        # Warns when a tracked .gitignore mentions private
        (repo / ".gitignore").write_text("/private\n", encoding="utf-8")
        run_cmd(["git", "add", ".gitignore"], cwd=repo, env=self.git_env)
        run_cmd(["git", "commit", "-qm", "ig"], cwd=repo, env=self.git_env)
        r_warn = run_cmd([str(BIN / "agt-init"), "private", str(repo)])
        self.assertEqual(r_warn.returncode, 0)
        self.assertIn("warning:", r_warn.stdout)


class TestGuardBashHook(unittest.TestCase):
    def check_cmd(self, cmd, *, env=None, tool="Bash"):
        payload = json.dumps({"tool_name": tool, "tool_input": {"command": cmd}})
        return run_cmd([str(HOOK)], stdin_text=payload, env=env)

    def test_denies_unsafe_loops(self):
        for cmd in (
            "while pgrep -f myjob; do sleep 1; done",
            "until ps aux | grep myjob; do sleep 2; done",
            "bash -c 'while pgrep -f worker; do sleep 1; done'",
        ):
            r = self.check_cmd(cmd)
            self.assertEqual(r.returncode, 0)
            data = json.loads(r.stdout)
            self.assertEqual(data["hookSpecificOutput"]["permissionDecision"], "deny", cmd)

    def test_allows_safe_commands_and_fails_open(self):
        for cmd in (
            "while pgrep -x myjob; do sleep 1; done",
            "while pgrep -f '[m]yjob'; do sleep 1; done",
            "while ps aux | grep myjob | grep -v grep; do sleep 1; done",
            "pgrep -f myjob",
            "while pgrep -f myjob; do sleep 1; done # agt-guard: allow",
        ):
            r = self.check_cmd(cmd)
            self.assertEqual(r.returncode, 0)
            self.assertEqual(r.stdout.strip(), "", cmd)

        r_off = self.check_cmd("while pgrep -f myjob; do sleep 1; done", env={"AGT_GUARD": "off"})
        self.assertEqual(r_off.stdout.strip(), "")

        r_badjson = run_cmd([str(HOOK)], stdin_text="not json")
        self.assertEqual(r_badjson.returncode, 0)
        self.assertEqual(r_badjson.stdout.strip(), "")

        r_arg = run_cmd([str(HOOK), "--bogus"])
        self.assertEqual(r_arg.returncode, 1)


class TestInstaller(unittest.TestCase):
    def setUp(self):
        self.fake_home = Path(tempfile.mkdtemp(prefix="test-home-"))

    def tearDown(self):
        shutil.rmtree(self.fake_home, ignore_errors=True)

    def test_install_backup_prune_check_and_uninstall(self):
        env = {
            "HOME": str(self.fake_home),
            "XDG_STATE_HOME": str(self.fake_home / ".local" / "state"),
            "PATH": f"{self.fake_home / '.local' / 'bin'}:{os.environ['PATH']}",
        }

        # Pre-existing real file -> backed up
        codex_dir = self.fake_home / ".codex"
        codex_dir.mkdir(parents=True)
        (codex_dir / "AGENTS.md").write_text("old codex rules\n", encoding="utf-8")

        # Retired dangling links pointing into this repo -> pruned
        (self.fake_home / ".local" / "bin").mkdir(parents=True)
        (self.fake_home / ".local" / "bin" / "agt-old").symlink_to(ROOT / "bin" / "agt-old")
        (self.fake_home / ".claude" / "hooks").mkdir(parents=True)
        (self.fake_home / ".claude" / "hooks" / "agt-log-web").symlink_to(ROOT / "hooks" / "agt-log-web")
        (self.fake_home / ".claude" / "agents").symlink_to(ROOT / "claude" / "agents")

        # Foreign symlink -> kept on uninstall
        (self.fake_home / ".local" / "bin" / "other-tool").symlink_to("/bin/true")

        # Existing ~/.claude/settings.json with user keys, another hook, and retired agt-log-web
        settings_path = self.fake_home / ".claude" / "settings.json"
        settings_path.write_text(
            json.dumps({
                "model": "opus",
                "permissions": {"allow": ["Read"]},
                "hooks": {
                    "PreToolUse": [
                        {"matcher": "Edit", "hooks": [{"type": "command", "command": "/usr/local/bin/other-hook"}]}
                    ],
                    "PostToolUse": [
                        {"matcher": "WebFetch|WebSearch", "hooks": [{"type": "command", "command": "$HOME/.claude/hooks/agt-log-web"}]}
                    ],
                },
            }) + "\n",
            encoding="utf-8",
        )

        r1 = run_cmd([str(INSTALL)], env=env)
        self.assertEqual(r1.returncode, 0, r1.stdout + r1.stderr)
        self.assertIn("backup", r1.stdout)
        self.assertIn("prune", r1.stdout)
        self.assertIn("update  ~/.claude/settings.json", r1.stdout)

        # Verify non-destructive merge of ~/.claude/settings.json
        merged = json.loads(settings_path.read_text(encoding="utf-8"))
        self.assertEqual(merged["model"], "opus")
        self.assertEqual(merged["permissions"], {"allow": ["Read"]})
        self.assertEqual(merged["cleanupPeriodDays"], 365)
        pre_cmds = [h["command"] for g in merged["hooks"]["PreToolUse"] for h in g["hooks"]]
        self.assertIn("/usr/local/bin/other-hook", pre_cmds)
        self.assertIn("$HOME/.claude/hooks/agt-guard-bash", pre_cmds)
        self.assertNotIn("PostToolUse", merged["hooks"])  # retired agt-log-web pruned
        settings_backups = list((self.fake_home / ".local" / "state" / "agent-config" / "backup").glob("*/.claude/settings.json"))
        self.assertEqual(len(settings_backups), 1)

        # Verify higher user cleanupPeriodDays is preserved
        merged["cleanupPeriodDays"] = 730
        settings_path.write_text(json.dumps(merged, indent=2) + "\n", encoding="utf-8")
        r_keep = run_cmd([str(INSTALL)], env=env)
        self.assertEqual(r_keep.returncode, 0, r_keep.stdout + r_keep.stderr)
        self.assertEqual(json.loads(settings_path.read_text(encoding="utf-8"))["cleanupPeriodDays"], 730)

        # Verify all 3 vendors + shared + bin
        expected = [
            (self.fake_home / ".agents" / "AGENTS.md", ROOT / "shared" / "AGENTS.md"),
            (self.fake_home / ".claude" / "CLAUDE.md", ROOT / "claude" / "CLAUDE.md"),
            (self.fake_home / ".claude" / "rules", ROOT / "claude" / "rules"),
            (self.fake_home / ".claude" / "hooks" / "agt-guard-bash", ROOT / "hooks" / "agt-guard-bash"),
            (self.fake_home / ".codex" / "AGENTS.md", ROOT / "shared" / "AGENTS.md"),
            (self.fake_home / ".gemini" / "GEMINI.md", ROOT / "shared" / "AGENTS.md"),
            (self.fake_home / ".gemini" / "config" / "AGENTS.md", ROOT / "shared" / "AGENTS.md"),
            (self.fake_home / ".local" / "bin" / "agt-fetch", ROOT / "bin" / "agt-fetch"),
            (self.fake_home / ".local" / "bin" / "agt-stamp", ROOT / "bin" / "agt-stamp"),
            (self.fake_home / ".local" / "bin" / "agt-init", ROOT / "bin" / "agt-init"),
            (self.fake_home / ".claude" / "skills" / "research-workspace", ROOT / "shared" / "skills" / "research-workspace"),
            (self.fake_home / ".codex" / "skills" / "private-workspace", ROOT / "shared" / "skills" / "private-workspace"),
            (self.fake_home / ".codex" / "skills" / "audit-agent-config", ROOT / "shared" / "skills" / "audit-agent-config"),
            (self.fake_home / ".gemini" / "skills" / "julia-env", ROOT / "shared" / "skills" / "julia-env"),
            (self.fake_home / ".gemini" / "config" / "skills" / "julia-env", ROOT / "shared" / "skills" / "julia-env"),
        ]
        for dest, src in expected:
            self.assertTrue(dest.is_symlink(), f"missing symlink: {dest}")
            self.assertEqual(Path(os.readlink(dest)), src)

        # Pruned retired symlinks
        self.assertFalse((self.fake_home / ".local" / "bin" / "agt-old").is_symlink())
        self.assertFalse((self.fake_home / ".claude" / "hooks" / "agt-log-web").is_symlink())
        self.assertFalse((self.fake_home / ".claude" / "agents").is_symlink())

        # Backup preserved old content
        backups = list((self.fake_home / ".local" / "state" / "agent-config" / "backup").glob("*/.codex/AGENTS.md"))
        self.assertEqual(len(backups), 1)
        self.assertEqual(backups[0].read_text(encoding="utf-8"), "old codex rules\n")

        # --check passes now
        r_chk = run_cmd([str(INSTALL), "--check"], env=env)
        self.assertEqual(r_chk.returncode, 0, r_chk.stdout)

        # --uninstall removes repo links and agt-guard-bash hook, keeps foreign link and other settings
        r_un = run_cmd([str(INSTALL), "--uninstall"], env=env)
        self.assertEqual(r_un.returncode, 0, r_un.stdout)
        self.assertFalse((self.fake_home / ".codex" / "AGENTS.md").is_symlink())
        self.assertTrue((self.fake_home / ".local" / "bin" / "other-tool").is_symlink())
        after_un = json.loads(settings_path.read_text(encoding="utf-8"))
        self.assertEqual(after_un["model"], "opus")
        self.assertEqual(after_un["cleanupPeriodDays"], 730)
        un_cmds = [h["command"] for g in after_un["hooks"]["PreToolUse"] for h in g["hooks"]]
        self.assertEqual(un_cmds, ["/usr/local/bin/other-hook"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
