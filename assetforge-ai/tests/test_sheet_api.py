"""HTTP coverage without Blender or a GPU."""
import io
import os
import tempfile
import threading
import time
import unittest
from unittest.mock import patch

from PIL import Image
from fastapi.testclient import TestClient
from assetforge.api import create_app
from assetforge import blender


class BlockingRun:
    sandbox = "test"

    def __init__(self, *args, prepared):
        self.reason = None
        self.event = threading.Event()

    def wait(self):
        self.event.wait(8)
        return 1

    def stop(self, reason):
        self.reason = reason
        self.event.set()


class Sheets(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.enterContext(patch.dict(os.environ, ASSETFORGE_DATA=temp.name))
        self.enterContext(patch.object(blender, "locate", return_value=blender.BlenderInfo(
            "/test/blender", "4.3.2", "test", True)))
        self.enterContext(patch.object(blender, "sandbox_kind", return_value="none"))
        self.client = self.enterContext(TestClient(create_app(BlockingRun)))
        project = self.client.get("/api/projects").json()[0]["id"]
        self.url = "/api/sheets/mol?project_id=" + project

    def upload(self, size=(1536,1024)):
        buf = io.BytesIO()
        Image.new("RGB", size, "white").save(buf, "PNG")
        return self.client.post(self.url, content=buf.getvalue(), headers={"content-type":"image/png"})

    def wait_for(self, jid, state):
        for _ in range(200):
            jobs = self.client.get("/api/jobs").json()
            if any(j["id"] == jid and j["status"] == state for j in jobs):
                return
            time.sleep(.02)
        self.fail(str(jobs))

    def test_input(self):
        self.assertEqual(self.client.get("/sheets").status_code, 200)
        self.assertEqual(self.client.post(self.url, content=b"bad").status_code, 415)
        self.assertEqual(self.upload((100,100)).status_code, 422)
        self.assertEqual(self.client.post(self.url,content=b"bad",headers={"content-type":"image/png"}).status_code,422)
        self.assertEqual(self.client.get("/api/sheets").json(), [])

    def test_cancel_and_retry(self):
        job = self.upload().json()
        self.wait_for(job["id"], "running")
        queued = self.upload().json()
        self.wait_for(queued["id"], "queued")
        for item in (queued,job):
            self.client.post("/api/jobs/"+item["id"]+"/cancel").raise_for_status()
            self.wait_for(item["id"], "cancelled")
        retry = self.client.post("/api/jobs/"+job["id"]+"/retry").json()
        self.assertEqual(retry["version_id"],job["version_id"])
        self.wait_for(retry["id"],"running")
        self.assertEqual(len(self.client.get("/api/sheets").json()),2)
        self.assertEqual(self.client.get("/api/assets").json(),[])
        self.client.post("/api/jobs/"+retry["id"]+"/cancel").raise_for_status()
        self.wait_for(retry["id"],"cancelled")


if __name__ == "__main__":
    unittest.main()
