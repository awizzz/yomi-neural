import unittest

from yomi_neural.evaluation import score_action
from yomi_neural.model import Action, FighterState, GameState, Vec2
from yomi_neural.opponent_model import OpponentModel
from yomi_neural.policies import HeuristicPolicy, RandomPolicy


def sample_state(actions=()):
    return GameState(
        self_state=FighterState(900, 1000, Vec2(0, 0), meter=2, burst=1),
        opponent_state=FighterState(250, 1000, Vec2(45, 0), meter=1, burst=0),
        available_actions=tuple(actions),
    )


class PolicyTests(unittest.TestCase):
    def test_random_policy_selects_legal_action(self):
        actions = (Action("Wait"), Action("Kick"))
        decision = RandomPolicy(seed=1).choose(sample_state(actions))
        self.assertIn(decision.action, actions)

    def test_heuristic_prefers_confirmed_kill_at_close_range(self):
        actions = (
            Action("Jab", category="attack", startup=4, recovery=8, range=70, damage=80),
            Action("Heavy", category="attack", startup=9, recovery=14, range=70, damage=300),
        )
        decision = HeuristicPolicy().choose(sample_state(actions))
        self.assertEqual(decision.action.name, "Heavy")

    def test_heuristic_uses_learned_block_habit(self):
        actions = (
            Action("Jab", category="attack", startup=5, recovery=8, range=70, damage=80),
            Action("Grab", category="grab", startup=5, recovery=8, range=70, damage=80),
        )
        policy = HeuristicPolicy()
        for _ in range(12):
            policy.opponent_model.observe("Block", "block", 45)
        decision = policy.choose(sample_state(actions))
        self.assertEqual(decision.action.name, "Grab")
        self.assertIn("opponent_model", decision.candidates[0].terms)

    def test_whiffing_move_is_penalized(self):
        state = GameState(
            self_state=FighterState(1000, 1000, Vec2(0, 0)),
            opponent_state=FighterState(1000, 1000, Vec2(400, 0)),
        )
        short = score_action(state, Action("Short", category="attack", range=30, damage=200))
        long = score_action(state, Action("Long", category="attack", range=450, damage=120))
        self.assertGreater(long.total, short.total)


class OpponentModelTests(unittest.TestCase):
    def test_model_learns_repeated_blocking(self):
        model = OpponentModel()
        for _ in range(8):
            model.observe("Block", "block", 50)
        probabilities = model.probabilities(50)
        self.assertGreater(probabilities["block"], probabilities["attack"])
        self.assertAlmostEqual(sum(probabilities.values()), 1.0)

    def test_model_learns_action_transitions(self):
        model = OpponentModel()
        for _ in range(6):
            model.observe("Block", "block", 50)
            model.observe("Kick", "attack", 50)
        model.observe("Block", "block", 50)
        probabilities = model.probabilities(50)
        snapshot = model.snapshot(50)
        self.assertGreater(probabilities["attack"], probabilities["block"])
        self.assertEqual(snapshot["source"], "after:block")


if __name__ == "__main__":
    unittest.main()
