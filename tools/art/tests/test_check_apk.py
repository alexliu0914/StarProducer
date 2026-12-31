import contextlib
import io
import json
import os
import subprocess
import unittest

import support
import check_apk
from check_apk import Expected, check_apk as check

CERT = "8c" * 32
STAMP = {"data/build_info.json": json.dumps({"commit": "45ffa4f"}).encode(), "src/game.gdc": b"x", "scenes/title.scn": b"y"}
EXPECTED = Expected("com.starproducer.game", "0.1.0", 100, CERT, "45ffa4f")


def badging(name="com.starproducer.game", code="100", version="0.1.0", extra=""):
    return f"package: name='{name}' versionCode='{code}' versionName='{version}' platformBuildVersionName='16'\nsdkVersion:'24'\n{extra}"


def certs(digest=CERT, signers=1):
    return "Verifies\nNumber of signers: %d\n" % signers + "".join(f"Signer #{n + 1} certificate SHA-256 digest: {digest}\n" for n in range(signers))


class CheckApk(unittest.TestCase):
    def problems(self, files=None, badge=None, cert=None, **options):
        return check(support.apk(STAMP if files is None else files, **options), badging() if badge is None else badge, certs() if cert is None else cert, EXPECTED)

    def test_a_correct_build_passes(self):
        self.assertEqual(self.problems(), [])

    def test_every_identity_must_match(self):
        for label, badge in {"套件名稱": badging(name="com.other.game"), "versionCode": badging(code="1"), "versionName": badging(version="0.0.1")}.items():
            with self.subTest(label):
                self.assertEqual(len(self.problems(badge=badge)), 1)
                self.assertIn(label, self.problems(badge=badge)[0])
        self.assertTrue(self.problems(badge=""))

    def test_the_signature_must_be_the_registered_one(self):
        for label, cert in {"別的金鑰": certs("ab" * 32), "沒有簽章": "", "兩個簽署者": certs(signers=2)}.items():
            with self.subTest(label):
                self.assertIn("簽章", self.problems(cert=cert)[0])

    def test_network_permission_is_refused(self):
        self.assertIn("網路", self.problems(badge=badging(extra="uses-permission: name='android.permission.INTERNET'\n"))[0])

    def test_the_commit_inside_must_be_the_one_built(self):
        for label, body in {"別的 commit": b'{"commit": "0000000"}', "損壞": b"{", "陣列": b"[]"}.items():
            with self.subTest(label):
                self.assertIn("commit", self.problems(STAMP | {"data/build_info.json": body})[0])
        self.assertIn("commit", self.problems({"src/game.gdc": b"x"})[0])

    def test_development_files_never_ship(self):
        for path in ("tests/test_a.gdc", "tests/fixtures/saves/a.json", "tools/prototypes/p1_4d/base.gdc", "docs/images/a.json", "art_sources/p13b/a.txt", "prompts/a.md"):
            with self.subTest(path):
                found = self.problems(STAMP | {path: b"x"})
                self.assertEqual(len(found), 1)
                self.assertIn(path, found[0])
        draft = support.import_pair("docs/images/p14c/compare-1.jpg", support.ctex(64, 64))
        self.assertTrue(any("docs/images" in problem or "assets/" in problem for problem in self.problems(STAMP | draft)))

    def test_unverifiable_packages_are_refused(self):
        self.assertTrue(self.problems(listing=False))
        self.assertIn("無法", check(b"hello", badging(), certs(), EXPECTED)[0])

    def test_only_debug_arm64_is_expected(self):
        self.assertIn("arm64", self.problems(abi="x86_64")[0])

    def test_the_command_reports_and_fails(self):
        with support.tempfile.TemporaryDirectory() as folder:
            root = support.pathlib.Path(folder)
            (root / "a.apk").write_bytes(support.apk(STAMP))
            (root / "badging").write_text(badging(), encoding="utf-8")
            (root / "certs").write_text(certs(), encoding="utf-8")
            arguments = [str(root / "a.apk"), "--badging", str(root / "badging"), "--certs", str(root / "certs"), "--application-id", "com.starproducer.game",
                         "--version-name", "0.1.0", "--version-code", "100", "--cert-sha256", CERT]
            output = io.StringIO()
            with contextlib.redirect_stdout(output), contextlib.redirect_stderr(output):
                self.assertEqual(check_apk.main(arguments + ["--commit", "45ffa4f"]), 0)
                self.assertEqual(check_apk.main(arguments + ["--commit", "0000000"]), 1)
            self.assertIn("0000000", output.getvalue())



@unittest.skipIf(os.name == "nt", "建置腳本在 Linux 執行")
class StampBuild(support.FolderCase):
    """標示的 commit 必須就是實際的內容。"""

    def setUp(self):
        super().setUp()
        root = support.TOOLS.parents[1]
        for name in ("tools/common.sh", "tools/versions.env", ".gitignore"):
            self.write(name, (root / name).read_bytes())
        self.write("data/a.json", "{}")
        self.git("init", "-q")
        self.commit()

    def git(self, *arguments):
        return subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false", *arguments], cwd=self.folder, check=True, capture_output=True, text=True).stdout.strip()

    def commit(self):
        self.git("add", "-A")
        self.git("commit", "-qm", "x")

    def stamp(self):
        return subprocess.run(["bash", "-c", "source tools/common.sh; stamp_build"], cwd=self.folder, capture_output=True, text=True).returncode

    def test_the_commit_is_written(self):
        self.assertEqual(self.stamp(), 0)
        self.assertEqual(json.loads((self.folder / "data/build_info.json").read_text())["commit"], self.git("rev-parse", "--short=7", "HEAD"))
        self.assertEqual(self.git("status", "--porcelain"), "")

    def test_uncommitted_content_is_refused(self):
        for label, name in {"修改": "data/a.json", "還沒加入的檔案": "data/extra.json"}.items():
            with self.subTest(label):
                self.write(name, "[]")
                self.assertNotEqual(self.stamp(), 0)
                self.assertFalse((self.folder / "data/build_info.json").exists())
                self.commit()


if __name__ == "__main__":
    unittest.main()
