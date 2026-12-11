import copy
import json
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from score_feature_design import score


ROOT = Path(__file__).resolve().parents[1]
EXAMPLE = ROOT / "evaluation/feature-design-examples/contracts-api-and-nightly-sync.json"
MISSING = "microsoft/knowledge/feature-design/nonexistent-dependency-article.md"
PWSH = shutil.which("pwsh")


class FeatureDesignReportTests(unittest.TestCase):
    def setUp(self):
        self.report = json.loads(EXAMPLE.read_text(encoding="utf-8"))
        self.dependency = {"app": "Example Connector", "reason": "Provides the posting integration."}

    def check_result(self, case, prefix, expected):
        matched = [ok for ok, label in score(case, self.report, ROOT) if label.startswith(prefix)]
        self.assertEqual(matched, [expected])

    def test_dependency_citations_must_be_listed_and_exist(self):
        case = {"expected-outcomes": [self.report["outcome"]]}
        self.report["design"]["dependencies"] = [self.dependency]
        self.assertTrue(all(ok for ok, _ in score(case, self.report, ROOT)))

        self.dependency["knowledge"] = [MISSING]
        self.check_result(case, "design paths are listed in knowledge", False)
        self.report["knowledge"].append({"path": MISSING, "used-for": "dependency", "constraints": ["Install the connector."]})
        self.check_result(case, "cited articles exist", False)

        self.report["knowledge"].pop()
        self.dependency["knowledge"] = [self.report["knowledge"][0]["path"]]
        self.assertTrue(all(ok for ok, _ in score(case, self.report, ROOT)))

    def test_no_knowledge_requires_all_design_sections_to_be_empty(self):
        populated = {section: [dict(entries[0], knowledge=[])] for section, entries in self.report["design"].items()}
        populated["dependencies"] = [self.dependency]
        self.report["outcome"] = "no-knowledge"
        self.report["knowledge"] = []
        self.report["summary"].update(candidates=0, selected=0)
        self.report["design"] = {section: [] for section in populated}
        case = {"expected-outcomes": ["no-knowledge"]}
        self.assertTrue(all(ok for ok, _ in score(case, self.report, ROOT)))

        for section, entries in populated.items():
            with self.subTest(section=section):
                self.report["design"][section] = entries
                self.check_result(case, "schema valid", False)
                self.report["design"][section] = []

    def test_sales_target_does_not_match_purchase_or_a_longer_name(self):
        wanted = "Item Charge Assgnt. (Sales)"
        case = {
            "expected-outcomes": [self.report["outcome"]],
            "must-extend": [wanted],
            "must-cover-any": [{"why": "sales target", "any": [{"object-target": wanted}]}],
        }
        for target, expected in [
            ("Item Charge Assgnt. (Purch.)", False),
            ("Legacy Item Charge Assgnt. (Sales) Buffer", False),
            ('"ITEM CHARGE ASSGNT. (Sales)"', True),
        ]:
            with self.subTest(target=target):
                self.report["design"]["objects"][0]["target"] = target
                self.check_result(case, "designs object for", expected)
                self.check_result(case, "covers: sales target", expected)

    @unittest.skipUnless(PWSH, "PowerShell is required to exercise the Markdown renderer")
    def test_renderer_distinguishes_agent_judgment_from_broken_citations(self):
        grounded = copy.copy(self.dependency)
        grounded.update(app="Grounded Connector", knowledge=[self.report["knowledge"][0]["path"]])
        self.report["design"]["dependencies"] = [self.dependency, grounded]
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "report.json"

            def render():
                path.write_text(json.dumps(self.report), encoding="utf-8")
                return subprocess.run(
                    [PWSH, "-NoProfile", "-File", str(ROOT / "tools/ConvertTo-FeatureDesignMarkdown.ps1"), "-ReportPath", str(path)],
                    capture_output=True,
                    text=True,
                    check=False,
                )

            result = render()
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("**Example Connector**: Provides the posting integration. agent judgment", result.stdout)
            self.assertIn("**Grounded Connector**: Provides the posting integration. [1]", result.stdout)

            grounded["knowledge"] = [MISSING]
            result = render()
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("Design citation is not listed in knowledge", result.stderr)

            self.report["knowledge"].append({"path": MISSING, "used-for": "dependency", "constraints": ["Install the connector."]})
            result = render()
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("Cited article does not exist", result.stderr)

            self.report["outcome"] = "no-knowledge"
            self.report["knowledge"] = []
            result = render()
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("A no-knowledge report must not contain design entries", result.stderr)

            for entries in self.report["design"].values():
                entries.clear()
            result = render()
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("no design produced", result.stdout)
            self.assertNotIn("Required app dependencies", result.stdout)


if __name__ == "__main__":
    unittest.main()
