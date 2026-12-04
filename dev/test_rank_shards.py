"""The per-specialization rank workers must produce the existing addon data layout."""
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import rank_shards as ranks
from talent_profiles import UPSTREAM_REVISION, talents_for


class RankWorkers(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.addCleanup(os.chdir, Path.cwd())
        os.chdir(self.tmp.name)
        self.roles = (*ranks.DPS_ROLES, 'restoration')
        builds = [f'{role}="{talents_for(role)}"' for role in self.roles]
        sections = []
        for role in self.roles:
            rows = []
            lines = []
            for i in range(32):
                gear = list(range(i + 100, i + 117))
                row = {'gear': gear, 'perf': 10 + i, 'se': 0.5}
                if role in ranks.DPS_ROLES:
                    row['dps'] = row['perf']
                rows.append(row)
                line = ['gear={' + ','.join(map(str, gear)) + '}']
                line += [f'{k}={v}' for k, v in row.items() if k != 'gear']
                line.append('bonuses={}')
                lines.append('{\n' + ',\n'.join(line) + '\n}')
            artifact = {'role': role, 'revision': UPSTREAM_REVISION, 'fingerprint': '0' * 64, 'sets': rows}
            Path(f'shaman-role-{role}.json').write_text(json.dumps(artifact))
            sections.append(role + '={' + ','.join(lines) + '}')
        self.base = (f'local _, ns = ...\nns.data = {{\nrevision="{UPSTREAM_REVISION}",\nbuilds={{\n'
                     + ',\n'.join(builds) + '\n},\nsets={\n' + ',\n'.join(sections) + '\n}\n}\n')

    @staticmethod
    def simulator(cmd, *, input, **kwargs):
        rank = int(cmd[-1])
        rows = json.loads(input)
        scores = [[row['gear'][0] + rank, 0.5] for row in rows]
        return subprocess.CompletedProcess(cmd, 0, '\n'.join(map(json.dumps, scores)))

    def test_split_merge_matches_old_workers_and_rejects_stale_rows(self):
        with patch.object(subprocess, 'run', side_effect=self.simulator):
            # Role workers start before a fresh Data.lua even exists.
            for role in ranks.DPS_ROLES:
                for part in range(ranks.ROLE_PARTS):
                    ranks.main(['role', role, str(part), 'upstream', './measure'])
            Path('Data.lua').write_text(self.base)
            for part in range(ranks.BUNDLE_PARTS):
                ranks.main([str(part), 'upstream', './measure'])

        ranks.main(['merge'])
        expected = Path('Data.lua').read_bytes()
        self.assertEqual(expected.count(b';r.ranks='), 64)
        Path('Data.lua').write_text(self.base)
        ranks.main(['merge-roles'])
        self.assertEqual(Path('Data.lua').read_bytes(), expected)
        ranks.main(['merge-roles'])
        self.assertEqual(Path('Data.lua').read_bytes(), expected)

        artifact = next(f for f in Path('.').glob('rank-enhancement-*.json')
                        if json.loads(f.read_text())['scores'])
        original = artifact.read_text()
        bad = json.loads(original)
        bad['scores'][0][0] += 1
        artifact.write_text(json.dumps(bad))
        with self.assertRaisesRegex(ValueError, 'wrong baseline row'):
            ranks.main(['merge-roles'])
        self.assertEqual(Path('Data.lua').read_bytes(), expected)
        artifact.write_text(original)

        role_file = Path('shaman-role-enhancement.json')
        role_file.write_text(role_file.read_text() + '\n')
        with self.assertRaisesRegex(ValueError, 'does not match base data'):
            ranks.main(['merge-roles'])
        Path('Data.lua').write_text(self.base.replace('dps=10,', 'dps=11,', 1))
        with self.assertRaisesRegex(ValueError, 'do not match Data.lua'):
            ranks.main(['merge-roles'])

    def test_fixed_healer_has_no_rank_worker(self):
        with self.assertRaisesRegex(ValueError, 'DPS specialization'):
            ranks.main(['role', 'restoration', '0', 'upstream', './measure'])


if __name__ == '__main__':
    unittest.main()
