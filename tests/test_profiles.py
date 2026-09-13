import unittest

from yomi_neural.model import Action, FighterState, GameState, Vec2
from yomi_neural.profiles import PROFILES, build_heuristic_policy, get_profile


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

    def test_humanish_is_fallible_but_no_mercy_is_not(self):
        state = GameState(
            FighterState(1000, 1000, Vec2(0, 0)),
            FighterState(1000, 1000, Vec2(40, 0)),
            available_actions=(
                Action("Heavy", category="attack", startup=5, recovery=8, range=80, damage=220),
                Action("Jab", category="attack", startup=4, recovery=5, range=70, damage=90),
                Action("Block", category="defense"),
                Action("Backdash", category="movement"),
            ),
        )
        human = build_heuristic_policy("human-ish", seed=1337)
        merciless = build_heuristic_policy("no-mercy", seed=1337)
        human_choices = [human.choose(state).action.name for _ in range(80)]
        merciless_choices = [merciless.choose(state).action.name for _ in range(80)]
        best = merciless_choices[0]
        self.assertTrue(any(choice != best for choice in human_choices))
        self.assertEqual(set(merciless_choices), {best})


if __name__ == "__main__":
    unittest.main()
