import json
import unittest
from pathlib import Path

from score_feature_design import score


ROOT = Path(__file__).resolve().parents[1]
CASE_ID = "e-document-format-and-connector"
INTERFACE = "IDocumentResponseHandler"
SENDER = "IDocumentSender"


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
        enum_names = {
            "format-enum-value": "E-Document Format",
            "integration-enum-value": "Service Integration",
            "read-into-draft-enum-value": "E-Doc. Read into Draft",
        }
        for obj in self.report["design"]["objects"]:
            if obj["id"] in enum_names:
                obj["target"] = enum_names[obj["id"]]
        self.report["open-questions"] = [
            item for item in self.report["open-questions"]
            if "asynchron" not in item["question"].lower()
        ]

    def test_correctly_named_connector_scores_all_checks(self):
        self.connector["purpose"] = (
            f'Implements {SENDER}, IDocumentReceiver, and "{INTERFACE}".'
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
            f"Implements {SENDER}. Uses {INTERFACE} to poll.",
            f"Implements {SENDER}. Never implements {INTERFACE}.",
            f"Implements {SENDER}, {INTERFACE}Adapter.",
        ):
            with self.subTest(purpose=purpose):
                self.connector["purpose"] = purpose
                results = score(self.case, self.report, ROOT)
                self.assertEqual(
                    [label for ok, label in results if not ok],
                    [f"covers: {self.case['must-cover-any'][0]['why']}"],
                )

    def test_separate_response_handler_does_not_satisfy_sender(self):
        self.connector["purpose"] = f"Implements {SENDER}."
        self.report["design"]["objects"].append({
            **self.connector,
            "id": "separate-response-handler",
            "target": "Contoso Response Handler",
            "purpose": f"Implements {INTERFACE}.",
        })
        self.assert_only_async_check_fails()

    def test_quoted_interface_name_must_match_exactly(self):
        self.connector["purpose"] = f'Implements {SENDER} and "{INTERFACE} V2".'
        self.assert_only_async_check_fails()

    def assert_only_async_check_fails(self):
        results = score(self.case, self.report, ROOT)
        self.assertEqual(len(results), 13)
        self.assertEqual(
            [label for ok, label in results if not ok],
            [f"covers: {self.case['must-cover-any'][0]['why']}"],
        )


if __name__ == "__main__":
    unittest.main()
