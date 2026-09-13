import unittest

from yomi_neural.model import Action, FighterState, GameState, Vec2, WorldState
from yomi_neural.search import ExpectimaxSearch, SearchLimits, SearchPolicy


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


class TacticalSimulator:
    """Small deterministic game where greedy damage loses on the next turn."""

    def legal_opponent_actions(self, state):
        return (Action("Reply", category="attack"),)

    def step(self, state, own_action, opponent_action):
        del opponent_action
        tick = state.world.tick
        if tick == 0:
            if own_action.name == "Greedy":
                return GameState(
                    FighterState(500, 1000, Vec2(0, 0)),
                    FighterState(500, 1000, Vec2(40, 0)),
                    world=WorldState(tick=1),
                    available_actions=(Action("Forced", category="attack", damage=0),),
                )
            return GameState(
                FighterState(850, 1000, Vec2(0, 0)),
                FighterState(750, 1000, Vec2(40, 0)),
                world=WorldState(tick=1),
                available_actions=(Action("Finish", category="attack", damage=350),),
            )
        if state.self_state.hp == 500:
            return GameState(
                FighterState(100, 1000, Vec2(0, 0)),
                FighterState(500, 1000, Vec2(40, 0)),
                world=WorldState(tick=2),
            )
        return GameState(
            FighterState(850, 1000, Vec2(0, 0)),
            FighterState(250, 1000, Vec2(40, 0)),
            world=WorldState(tick=2),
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

    def test_depth_two_avoids_greedy_trap(self):
        state = GameState(
            FighterState(1000, 1000, Vec2(0, 0)),
            FighterState(1000, 1000, Vec2(40, 0)),
            world=WorldState(tick=0),
            available_actions=(
                Action("Greedy", category="attack", damage=500, range=80),
                Action("Setup", category="movement", damage=250, range=80),
            ),
        )
        policy = SearchPolicy(
            TacticalSimulator(),
            SearchLimits(max_depth=2, beam_width=4, max_nodes=100, think_time_ms=0),
        )
        result = policy.choose(state)
        self.assertEqual(result.action.name, "Setup")
        self.assertEqual(result.stats.depth_reached, 2)
        self.assertGreater(result.stats.nodes, 0)

    def test_node_budget_stops_search_cleanly(self):
        state = GameState(
            FighterState(1000, 1000, Vec2(0, 0)),
            FighterState(1000, 1000, Vec2(50, 0)),
            available_actions=tuple(Action(f"A{i}", damage=i * 10) for i in range(8)),
        )
        policy = SearchPolicy(
            FakeSimulator(),
            SearchLimits(max_depth=4, beam_width=8, max_nodes=2, think_time_ms=0),
        )
        result = policy.choose(state)
        self.assertTrue(result.stats.stopped_by_budget)
        self.assertLessEqual(result.stats.nodes, 2)
        self.assertIn(result.action, state.available_actions)


if __name__ == "__main__":
    unittest.main()
