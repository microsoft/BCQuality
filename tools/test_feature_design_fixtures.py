import json
import unittest
from pathlib import Path

from score_feature_design import score


ROOT = Path(__file__).resolve().parents[1]
CASE_ID = "e-document-format-and-connector"
INTERFACE = "IDocumentResponseHandler"


class AsyncConnectorFixtureTests(unittest.TestCase):
    def setUp(self):
        examples = ROOT / "evaluation/feature-design-examples"
        self.report = json.loads((examples / f"{CASE_ID}.json").read_text(encoding="utf-8"))
        fixtures = json.loads((examples.parent / "feature-design-fixtures.json").read_text(encoding="utf-8"))
        self.case = next(case for case in fixtures["cases"] if case["id"] == CASE_ID)
        self.connector = next(
            obj for obj in self.report["design"]["objects"]
            if obj["target"].startswith("Contoso E-Doc. Connector")
        )
        self.connector["target"] = "Contoso E-Doc. Connector"
        self.report["open-questions"] = [
            item for item in self.report["open-questions"]
            if "asynchron" not in item["question"].lower()
        ]

    def test_correctly_named_connector_scores_all_checks(self):
        self.connector["purpose"] = (
            f"Implements IDocumentSender, IDocumentReceiver, and {INTERFACE}."
        )
        results = score(self.case, self.report, ROOT)
        self.assertEqual(len(results), 13)
        self.assertEqual([label for ok, label in results if not ok], [])

    def test_name_or_async_question_does_not_replace_implementation(self):
        self.connector["target"] = INTERFACE
        self.report["open-questions"].append({
            **self.report["open-questions"][0],
            "question": "Is delivery asynchronous?",
        })
        for purpose in (
            f"Uses {INTERFACE} to poll.",
            f"Never implements {INTERFACE}.",
            f"Implements {INTERFACE}Adapter.",
        ):
            with self.subTest(purpose=purpose):
                self.connector["purpose"] = purpose
                results = score(self.case, self.report, ROOT)
                self.assertEqual(
                    [label for ok, label in results if not ok],
                    [f"covers: {self.case['must-cover-any'][0]['why']}"],
                )


if __name__ == "__main__":
    unittest.main()
