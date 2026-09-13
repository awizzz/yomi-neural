import unittest

from yomi_neural.model import Action, FighterState, GameState, Vec2
from yomi_neural.search import ExpectimaxSearch


class FakeSimulator:
    def legal_opponent_actions(self, state):
        return (Action("Block", category="block"), Action("Attack", category="attack"))

    def step(self, state, own_action, opponent_action):
        damage = own_action.damage or 0
        opp_hp = max(0, state.opponent_state.hp - damage)
        return GameState(
            self_state=state.self_state,
            opponent_state=FighterState(opp_hp, 1000, Vec2(50, 0)),
            available_actions=state.available_actions,
        )


class SearchTests(unittest.TestCase):
    def test_expectimax_rewards_damage(self):
        state = GameState(
            FighterState(1000, 1000, Vec2(0, 0)),
            FighterState(1000, 1000, Vec2(50, 0)),
        )
        search = ExpectimaxSearch(FakeSimulator())
        probs = {"block": 0.5, "attack": 0.5}
        low = search.score_action(state, Action("Low", damage=100), probs)
        high = search.score_action(state, Action("High", damage=300), probs)
        self.assertGreater(high, low)


if __name__ == "__main__":
    unittest.main()
