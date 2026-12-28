import unittest

import support  # noqa: F401
import memory_model


class Model(unittest.TestCase):
    def test_a_dialogue_does_not_depend_on_the_roster(self):
        self.assertEqual({memory_model.memory(count)["對話：1 背景＋1 立繪"] for count in memory_model.ROSTERS}, {26808061 + 10323472})

    def test_a_paged_list_stops_growing(self):
        name = next(name for name in memory_model.memory(2) if "看得到" in name)
        self.assertEqual(memory_model.memory(30)[name], memory_model.memory(50)[name])

    def test_shared_patches_are_the_smallest(self):
        for count in memory_model.ROSTERS:
            sizes = list(memory_model.capacity(count).values())
            self.assertEqual(min(sizes), sizes[-1])


if __name__ == "__main__":
    unittest.main()
