import unittest

from yomi_neural.model import Action, FighterState, GameState, Vec2, WorldState
from yomi_neural.optimization import ComboLimits, ComboOptimizer, DiOptimizer


class EdgeDiSimulator:
    def step_di(self, state, direction):
        # Positive X DI pushes this fixture closer to the right blast-zone edge;
        # negative X moves it back toward center and preserves more HP.
        x = state.self_state.position.x + direction.x * 80
        hp = 700 if direction.x <= 0 else 550
        return GameState(
            FighterState(hp, 1000, Vec2(x, 40)),
            state.opponent_state,
            world=state.world,
        )


class ScriptedComboSimulator:
    def step_combo(self, state, action):
        tick = state.world.tick
        opp_hp = state.opponent_state.hp
        meter = state.self_state.meter

        if tick == 0 and action.name == "Ender":
            damage = 320
            next_actions = ()
        elif tick == 0 and action.name == "Launcher":
            damage = 180
            next_actions = (Action("Route", category="attack"),)
        elif tick == 1 and action.name == "Route":
            damage = 220
            meter += 1
            next_actions = (Action("Finish", category="attack"),)
        elif tick == 2 and action.name == "Finish":
            damage = 450
            next_actions = ()
        else:
            damage = 0
            next_actions = ()

        return GameState(
            FighterState(1000, 1000, Vec2(0, 0), meter=meter),
            FighterState(max(0, opp_hp - damage), 1000, Vec2(480, 0)),
            world=WorldState(tick=tick + 1, stage_width=500),
            available_actions=next_actions,
        )


class DiOptimizerTests(unittest.TestCase):
    def test_di_prefers_survival_and_stage_room(self):
        state = GameState(
            FighterState(700, 1000, Vec2(450, 40)),
            FighterState(1000, 1000, Vec2(300, 0), combo_count=4),
            world=WorldState(stage_width=500),
        )
        result = DiOptimizer(EdgeDiSimulator()).choose(state)
        self.assertLessEqual(result.direction.x, 0)
        self.assertGreater(result.candidates[0].score, result.candidates[-1].score)


class ComboOptimizerTests(unittest.TestCase):
    def test_combo_search_prefers_longer_kill_route(self):
        state = GameState(
            FighterState(1000, 1000, Vec2(0, 0), meter=0),
            FighterState(800, 1000, Vec2(50, 0)),
            world=WorldState(tick=0, stage_width=500),
            available_actions=(
                Action("Ender", category="attack"),
                Action("Launcher", category="attack"),
            ),
        )
        optimizer = ComboOptimizer(
            ScriptedComboSimulator(),
            ComboLimits(max_depth=4, beam_width=4, max_nodes=50),
        )
        result = optimizer.choose(state)
        self.assertEqual(result.sequence, ("Launcher", "Route", "Finish"))
        self.assertGreaterEqual(result.candidates[0].damage, 800)
        self.assertGreater(result.nodes, 2)


if __name__ == "__main__":
    unittest.main()
