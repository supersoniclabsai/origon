from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import tempfile
import unittest

from server import Demo, Fault, Ledger, run


class PilotTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.db = Ledger(self.root / "ledger.sqlite")
        self.token = self.db.create("lab")
        self.task = dict(id="d"*64, model=Demo.model,
                         messages=[{"role":"user","content":"Private synthetic project"}])

    def test_auth_and_invoice(self):
        self.assertEqual(self.db.authenticate(self.token),"lab")
        with self.assertRaises(Fault):
            self.db.authenticate(self.token+"x")
        self.assertTrue(self.db.grant("lab",100,"invoice"))
        self.assertFalse(self.db.grant("lab",100,"invoice"))
        with self.assertRaises(Fault):
            self.db.grant("lab",101,"invoice")
        self.assertEqual(self.db.balance("lab"),100)

    def test_duplicate_charges(self):
        self.db.grant("lab",100,"invoice")
        def invoke(_):
            try:
                return run(self.db,Demo(),"lab",self.task)["charged"]
            except Fault as exc:
                self.assertEqual(exc.status,409)
                return 0
        with ThreadPoolExecutor(4) as pool:
            charges=list(pool.map(invoke,range(12)))
        self.assertEqual(sum(c>0 for c in charges),1)
        self.assertEqual(self.db.balance("lab"),100-sum(charges))
        raw=(self.root/"ledger.sqlite").read_bytes()
        self.assertNotIn(b"Private synthetic project",raw)
        self.assertNotIn(self.token.encode(),raw)

    def test_insufficient_and_declined(self):
        class Declined(Demo):
            def invoke(self,*args):
                raise Fault(422)
        with self.assertRaises(Fault) as err:
            run(self.db,Declined(),"lab",self.task)
        self.assertEqual(err.exception.status,402)
        self.db.grant("lab",100,"invoice")
        with self.assertRaises(Fault) as err:
            run(self.db,Declined(),"lab",self.task)
        self.assertEqual(err.exception.status,422)
        self.assertEqual(self.db.balance("lab"),100)

    def test_lost_response(self):
        class Ambiguous(Demo):
            def invoke(self,*args):
                raise TimeoutError()
        self.db.grant("lab",100,"invoice")
        with self.assertRaises(TimeoutError):
            run(self.db,Ambiguous(),"lab",self.task)
        self.assertLess(self.db.balance("lab"),100)
        self.assertEqual(self.db.settle("lab",self.task["id"],1),99)
        with self.assertRaises(Fault):
            self.db.settle("lab",self.task["id"],0)


if __name__ == "__main__":
    unittest.main()

