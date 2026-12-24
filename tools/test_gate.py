"""The gate itself must catch mistakes. python3 -m unittest discover tools"""
import copy, unittest
import gate


class Gate(unittest.TestCase):
    def setUp(self):
        self.registry, self.weights, self.page, self.readme = gate.load()

    def wrong(self, registry=None, weights=None, page=None, readme=None):
        return " ".join(gate.check(registry or self.registry, weights or self.weights, page or self.page, readme or self.readme))

    def test_today_passes(self):
        self.assertEqual(self.wrong(), "")

    def test_changed_file(self):
        self.assertIn("not the file that was tested", self.wrong(weights=self.weights[:-1] + b"\x01" + b""))

    def test_worse_model(self):
        r = copy.deepcopy(self.registry)
        for p in r["models"][-1]["people"]:
            p["later"] += 2
        r["models"][-1]["mean"]["later"] += 2
        self.assertIn("is worse than eyes-1 on later", self.wrong(r))

    def test_one_person_much_worse(self):
        r = copy.deepcopy(self.registry)
        a, b = r["models"][-1]["people"][:2]
        a["later"], b["later"] = a["later"] + 1.8, b["later"] - 1.8
        self.assertIn("much worse for p00", self.wrong(r))

    def test_polished_average(self):
        r = copy.deepcopy(self.registry)
        r["models"][-1]["mean"]["later"] = 1.0
        self.assertIn("does not match its 15 people", self.wrong(r))

    def test_page_with_other_numbers(self):
        self.assertIn("page shows other numbers", self.wrong(page=self.page.replace("1.64", "0.64")))


if __name__ == "__main__":
    unittest.main()
