"""Run with PYTHONPATH=backend python tests/test_sheet_fit.py."""
import json
import tempfile
import unittest
from pathlib import Path
from assetforge.sheet import promote


class SelectionTests(unittest.TestCase):
    def check_trial(self, scores, accepted):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            stage = root / 'candidate'
            stage.mkdir()
            for path, values in [(root,[.9]*4),(stage,scores)]:
                data = dict(materials=2,triangles=500, silhouette_iou=dict(zip(
                    ('front','left','back','right'),values)))
                (path / 'quality.json').write_text(json.dumps(data))
                for name in ['asset.glb','game_front.png','game_left.png','game_back.png',
                             'game_right.png','game_hero.png']:
                    (path/name).write_text(path.name)
            self.assertEqual(promote(root)['fit']['accepted'],accepted)
            self.assertEqual((root/'asset.glb').read_text(),stage.name if accepted else root.name)

    def test_better_all_views(self):
        self.check_trial([.91,.92,.91,.91],True)

    def test_reject_regression_despite_mean_gain(self):
        self.check_trial([.99,.89,.92,.92],False)

    def test_ignore_noise(self):
        self.check_trial([.9002]*4,False)


if __name__=='__main__':
    unittest.main()
