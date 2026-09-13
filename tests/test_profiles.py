import unittest

from yomi_neural.profiles import PROFILES, get_profile


class DifficultyProfileTests(unittest.TestCase):
    def test_all_public_profiles_resolve(self):
        for name in ("human-ish", "strong", "monster", "no-mercy"):
            self.assertEqual(get_profile(name).name, name)

    def test_strength_increases_search_budget_and_reduces_mistakes(self):
        ordered = [PROFILES[name] for name in ("human-ish", "strong", "monster", "no-mercy")]
        depths = [profile.search.max_depth for profile in ordered]
        nodes = [profile.search.max_nodes for profile in ordered]
        mistakes = [profile.mistake_rate for profile in ordered]
        self.assertEqual(depths, sorted(depths))
        self.assertEqual(nodes, sorted(nodes))
        self.assertEqual(mistakes, sorted(mistakes, reverse=True))

    def test_aliases_are_supported(self):
        self.assertEqual(get_profile("nightmare").name, "no-mercy")
        self.assertEqual(get_profile("human").name, "human-ish")

    def test_unknown_profile_fails_closed(self):
        with self.assertRaises(ValueError):
            get_profile("god-mode")


if __name__ == "__main__":
    unittest.main()
