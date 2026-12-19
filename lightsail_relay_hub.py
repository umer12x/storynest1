import asyncio
import json
import uuid
from typing import Dict
from fastapi import FastAPI, WebSocket, WebSocketDisconnect, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel

app = FastAPI(title="StoryNest Lightsail Image Relay Hub")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Active GPU Worker WebSocket connection
active_worker_ws: WebSocket | None = None

# Outstanding requests awaiting response: {request_id: asyncio.Future}
pending_requests: Dict[str, asyncio.Future] = {}

class GenerateImageRequest(BaseModel):
    prompt: str
    num_inference_steps: int = 1
    guidance_scale: float = 0.0

@app.get("/")
def health_check():
    return {
        "status": "online",
        "service": "StoryNest Lightsail Image Relay Hub",
        "gpu_worker_connected": active_worker_ws is not None
    }

@app.websocket("/ws/worker")
async def gpu_worker_endpoint(websocket: WebSocket):
    """
    WebSocket endpoint that your GPU PC connects to.
    The PC stays connected, receives generation tasks, and returns base64 images.
    """
    global active_worker_ws
    await websocket.accept()
    active_worker_ws = websocket
    print("🟢 [Hub] GPU Worker PC connected successfully!", flush=True)

    try:
        while True:
            raw_msg = await websocket.receive_text()
            data = json.loads(raw_msg)
            req_id = data.get("request_id")

            if req_id and req_id in pending_requests:
                future = pending_requests[req_id]
                if not future.done():
                    future.set_result(data)
    except WebSocketDisconnect:
        print("🔴 [Hub] GPU Worker PC disconnected.", flush=True)
    except Exception as e:
        print(f"⚠️ [Hub] Worker WebSocket error: {e}", flush=True)
    finally:
        active_worker_ws = None

@app.post("/generate")
async def generate_image(req: GenerateImageRequest):
    """
    HTTP POST endpoint called by Flutter: http://<LIGHTSAIL_IP>:8000/generate
    Relays prompt to GPU PC via WebSocket and returns the generated image.
    """
    global active_worker_ws
    if not active_worker_ws:
        raise HTTPException(
            status_code=503,
            detail="GPU Worker PC is not currently connected to the Lightsail Relay."
        )

    req_id = str(uuid.uuid4())
    loop = asyncio.get_running_loop()
    future = loop.create_future()
    pending_requests[req_id] = future

    payload = {
        "request_id": req_id,
        "prompt": req.prompt,
        "num_inference_steps": req.num_inference_steps,
        "guidance_scale": req.guidance_scale
    }

    try:
        # Send task to GPU worker
        await active_worker_ws.send_text(json.dumps(payload))
        print(f"🚀 [Hub] Dispatched task {req_id[:8]} to GPU Worker: '{req.prompt[:50]}...'", flush=True)

        # Wait up to 30 seconds for the GPU to finish rendering
        result = await asyncio.wait_for(future, timeout=30.0)

        if "error" in result:
            raise HTTPException(status_code=500, detail=result["error"])

        return {
            "image": result.get("image"),
            "inference_time": result.get("inference_time", 0.0),
            "status": "success"
        }
    except asyncio.TimeoutError:
        raise HTTPException(status_code=504, detail="GPU Worker timed out generating image.")
    finally:
        pending_requests.pop(req_id, None)

if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8000)

