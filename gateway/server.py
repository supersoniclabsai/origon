"""Local Origon credit pilot. No provider calls in demo mode."""
import argparse
from contextlib import contextmanager
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import os
import re
import secrets
import sqlite3


class Fault(Exception):
    def __init__(self, status):
        self.status = status


def require(condition, code=400):
    if not condition:
        raise Fault(code)


def hashed(text):
    return hashlib.sha256(text.encode()).hexdigest()


class Ledger:
    def __init__(self, path):
        self.path = path
        with self.transaction() as db:
            db.executescript("""
            CREATE TABLE IF NOT EXISTS accounts (
              name TEXT PRIMARY KEY, auth TEXT UNIQUE, balance INTEGER CHECK (balance>=0));
            CREATE TABLE IF NOT EXISTS grants (
              invoice TEXT PRIMARY KEY, name TEXT, amount INTEGER, created DEFAULT CURRENT_TIMESTAMP);
            CREATE TABLE IF NOT EXISTS runs (
              name TEXT, request TEXT, model TEXT, held INTEGER, state TEXT,
              cost INTEGER, input INTEGER, output INTEGER, created DEFAULT CURRENT_TIMESTAMP,
              PRIMARY KEY(name, request));
            """)

    @contextmanager
    def transaction(self):
        db = sqlite3.connect(self.path, timeout=10)
        try:
            with db:
                db.execute("BEGIN IMMEDIATE")
                yield db
        finally:
            db.close()

    def create(self, name):
        require(re.fullmatch(r"[A-Za-z0-9_-]{1,64}",name))
        token = secrets.token_urlsafe(32)
        with self.transaction() as db:
            db.execute("INSERT INTO accounts VALUES (?,?,0)", (name, hashed(token)))
        return token

    def authenticate(self, token):
        with self.transaction() as db:
            row = db.execute("SELECT name FROM accounts WHERE auth=?", (hashed(token),)).fetchone()
            require(row, 401)
            return row[0]

    def balance(self, name):
        with self.transaction() as db:
            return db.execute("SELECT balance FROM accounts WHERE name=?", (name,)).fetchone()[0]

    def grant(self, name, amount, invoice):
        require(0 < amount <= 10**9 and invoice)
        with self.transaction() as db:
            row = db.execute("SELECT name,amount FROM grants WHERE invoice=?", (invoice,)).fetchone()
            if row:
                require(row == (name,amount),409)
                return False
            require(db.execute("UPDATE accounts SET balance=balance+? WHERE name=?", (amount,name)).rowcount,404)
            db.execute("INSERT INTO grants(invoice,name,amount) VALUES (?,?,?)", (invoice,name,amount))
            return True

    def reserve(self, name, request, model, amount):
        with self.transaction() as db:
            require(not db.execute("SELECT 1 FROM runs WHERE name=? AND request=?", (name,request)).fetchone(),409)
            require(db.execute("UPDATE accounts SET balance=balance-? WHERE name=? AND balance>=?",
                               (amount,name,amount)).rowcount,402)
            db.execute("INSERT INTO runs(name,request,model,held,state) VALUES (?,?,?,?,'held')",
                       (name,request,model,amount))

    def settle(self, name, request, cost, incoming=None, outgoing=None):
        with self.transaction() as db:
            row = db.execute("SELECT held FROM runs WHERE name=? AND request=? AND state='held'",
                             (name,request)).fetchone()
            require(row and 0 <= cost <= row[0],409)
            db.execute("UPDATE runs SET state=?,cost=?,input=?,output=? WHERE name=? AND request=?",
                       ("settled" if cost else "released",cost,incoming,outgoing,name,request))
            db.execute("UPDATE accounts SET balance=balance+? WHERE name=?", (row[0]-cost,name))
            return db.execute("SELECT balance FROM accounts WHERE name=?", (name,)).fetchone()[0]


class Demo:
    demo = True
    model = "origon-offline-demo"
    max_output, rate_in, rate_out = 256, 10, 40

    def count(self, messages):
        return sum((len(m["content"].encode())+3)//4 for m in messages)

    def invoke(self, messages, incoming):
        return ("Offline pilot. The credit reservation and signature path worked. "
                "No model was called. Usage is simulated.", incoming, 26)


class Bedrock:
    demo = False

    def __init__(self):
        import boto3
        from botocore.config import Config
        self.model = os.environ["BEDROCK_MODEL"]
        self.max_output = int(os.environ["MAX_OUTPUT"])
        self.rate_in, self.rate_out = (int(os.environ[k]) for k in ("INPUT_PER_1K","OUTPUT_PER_1K"))
        require(self.model and 1 <= self.max_output <= 8192 and
                0 < min(self.rate_in,self.rate_out) <= max(self.rate_in,self.rate_out) < 10**7)
        self.client = boto3.client("bedrock-runtime", region_name=os.environ["AWS_REGION"],
                                   config=Config(retries={"total_max_attempts":1},read_timeout=100))

    def body(self, messages):
        return {"messages":[{"role":m["role"],"content":[{"text":m["content"]}]} for m in messages]}

    def count(self, messages):
        return self.client.count_tokens(modelId=self.model,input={"converse":self.body(messages)})["inputTokens"]

    def invoke(self, messages, incoming):
        from botocore.exceptions import ClientError
        try:
            response = self.client.converse(modelId=self.model,**self.body(messages),
                                            inferenceConfig={"maxTokens":self.max_output})
        except ClientError as err:
            if err.response["Error"]["Code"] in {
                "AccessDeniedException","ValidationException","ThrottlingException","ResourceNotFoundException"
            }:
                raise Fault(422) from None
            raise
        text = "\n".join(b["text"] for b in response["output"]["message"]["content"] if "text" in b)
        usage = response["usage"]
        return text, usage["inputTokens"], usage["outputTokens"]


def run(ledger, model, name, body):
    require(isinstance(body,dict) and body.get("model")==model.model)
    request, messages = body.get("id"), body.get("messages")
    require(isinstance(request,str) and re.fullmatch(r"[a-f0-9]{64}",request))
    require(isinstance(messages,list) and len(messages)%2==1 and len(messages)<=101)
    for i,m in enumerate(messages):
        require(isinstance(m,dict) and m.get("role")==("assistant" if i%2 else "user")
                and isinstance(m.get("content"),str) and m["content"].strip())

    def price(inp,out):
        return (model.rate_in*inp+model.rate_out*out+999)//1000
    inp = model.count(messages)
    held = price(inp,model.max_output)
    ledger.reserve(name,request,model.model,held)
    # Transport failures after submission leave the reservation for manual reconciliation.
    try:
        text, actual_in, actual_out = model.invoke(messages,inp)
    except Fault:
        ledger.settle(name,request,0)
        raise
    cost = price(actual_in,actual_out)
    require(text.strip() and 0 < cost <= held,503)
    balance = ledger.settle(name,request,cost,actual_in,actual_out)
    return dict(id=request,charged=cost,balance=balance,input=actual_in,output=actual_out,
                text=text,demo=model.demo)


class Handler(BaseHTTPRequestHandler):
    def log_message(self,*args):
        pass

    def handle_request(self):
        try:
            require("Origin" not in self.headers,403)
            header = self.headers.get("Authorization","")
            require(header.startswith("Bearer "),401)
            ledger, model = self.server.ledger, self.server.model
            name = ledger.authenticate(header[7:])
            if self.command=="GET" and self.path=="/v1/balance":
                result = dict(model=model.model,demo=model.demo,balance=ledger.balance(name))
            elif self.command=="POST" and self.path=="/v1/run":
                length = int(self.headers.get("Content-Length","0"))
                require(0<length<=2_000_000 and "Transfer-Encoding" not in self.headers,413)
                result = run(ledger,model,name,json.loads(self.rfile.read(length)))
            else:
                raise Fault(404)
            status = 200
        except Fault as exc:
            status,result = exc.status,{"error":"Request declined"}
        except (ValueError,UnicodeError):
            status,result = 400,{"error":"Invalid request"}
        except Exception:
            status,result = 503,{"error":"Check ledger before retrying"}
        data = json.dumps(result).encode()
        self.send_response(status)
        self.send_header("Content-Type","application/json")
        self.send_header("Cache-Control","no-store")
        self.send_header("Content-Length",str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    do_POST = do_GET = handle_request


def main():
    os.umask(0o077)
    parser=argparse.ArgumentParser()
    parser.add_argument("--db",default="pilot.sqlite")
    subs=parser.add_subparsers(dest="command",required=True)
    subs.add_parser("create").add_argument("name")
    grant=subs.add_parser("grant")
    grant.add_argument("name")
    grant.add_argument("credits",type=int)
    grant.add_argument("invoice")
    sub=subs.add_parser("settle")
    sub.add_argument("name")
    sub.add_argument("request")
    sub.add_argument("cost",type=int)
    subs.add_parser("held")
    serve=subs.add_parser("serve")
    serve.add_argument("--bedrock",action="store_true")
    opt=parser.parse_args()
    db=Ledger(opt.db)
    if opt.command=="create":
        print(db.create(opt.name))
    elif opt.command=="grant":
        print("Granted" if db.grant(opt.name,opt.credits,opt.invoice) else "Already credited")
    elif opt.command=="settle":
        print(db.settle(opt.name,opt.request,opt.cost))
    elif opt.command=="held":
        with db.transaction() as tx:
            for row in tx.execute("SELECT name,request,model,held,created FROM runs WHERE state='held'"):
                print(row)
    else:
        if opt.bedrock:
            require(os.environ.get("ORIGON_ALLOW_PAID_INFERENCE")=="yes",403)
        httpd=ThreadingHTTPServer(("127.0.0.1",8771),Handler)
        httpd.ledger=db
        httpd.model=Bedrock() if opt.bedrock else Demo()
        print("Origon pilot on 127.0.0.1:8771",httpd.model.model,flush=True)
        httpd.serve_forever()


if __name__=="__main__":
    main()

