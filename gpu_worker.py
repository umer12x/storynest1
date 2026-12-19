"""
StoryNest GPU Worker Client
============================
Run this script on the PC with the NVIDIA GPU.

Setup on GPU PC:
1. pip install websockets diffusers transformers accelerate torch pillow
2. Update LIGHTSAIL_IP below to your Lightsail public IP address.
3. Run: python gpu_worker.py
"""

import asyncio
import base64
import io
import json
import time
import torch
import websockets
from PIL import Image

# Set your Lightsail Server Public IP here:
LIGHTSAIL_IP = "15.206.155.202"
WS_URL = f"ws://{LIGHTSAIL_IP}:8000/ws/worker"

print("=========================================================")
print("🎮 [GPU Worker] Initializing PyTorch & SDXL-Turbo model...")
print("=========================================================")

device = "cuda" if torch.cuda.is_available() else "cpu"
print(f"🖥️ Using Compute Device: {device.upper()}")
if device == "cuda":
    print(f"🚀 GPU Model: {torch.cuda.get_device_name(0)}")

# Load the SDXL-Turbo text-to-image pipeline
try:
    from diffusers import AutoPipelineForText2Image
    pipeline = AutoPipelineForText2Image.from_pretrained(
        "stabilityai/sdxl-turbo",
        torch_dtype=torch.float16 if device == "cuda" else torch.float32,
        variant="fp16" if device == "cuda" else None
    )
    pipeline.to(device)
    print("✅ [SDXL-Turbo] Pipeline successfully loaded in memory!")
except Exception as e:
    print(f"⚠️ [Error loading SDXL-Turbo]: {e}")
    pipeline = None

async def run_worker():
    while True:
        try:
            print(f"\n📡 Connecting to Lightsail Hub: {WS_URL} ...", flush=True)
            async with websockets.connect(WS_URL, max_size=25 * 1024 * 1024, ping_interval=20) as ws:
                print("🟢 [GPU Worker] Connected! Standing by for generation prompts from StoryNest...", flush=True)

                while True:
                    msg = await ws.recv()
                    task = json.loads(msg)
                    req_id = task.get("request_id")
                    prompt = task.get("prompt", "")
                    steps = task.get("num_inference_steps", 1)
                    guidance = task.get("guidance_scale", 0.0)

                    print(f"\n🎨 [Task Received {req_id[:8]}] Prompt: '{prompt}'", flush=True)

                    start_time = time.time()
                    try:
                        if pipeline is None:
                            raise Exception("SDXL-Turbo model pipeline failed to load on this PC.")

                        # Generate Image on GPU (SDXL-Turbo renders in 1 step ~ 0.5s)
                        with torch.inference_mode():
                            image = pipeline(
                                prompt=prompt,
                                num_inference_steps=steps,
                                guidance_scale=guidance
                            ).images[0]

                        # Compress image to base64 JPEG
                        buffered = io.BytesIO()
                        image.save(buffered, format="JPEG", quality=85)
                        img_base64 = base64.b64encode(buffered.getvalue()).decode("utf-8")
                        elapsed = time.time() - start_time

                        print(f"⚡ [Render Finished in {elapsed:.2f}s] Sending image back to Lightsail...", flush=True)

                        response = {
                            "request_id": req_id,
                            "image": img_base64,
                            "inference_time": elapsed,
                            "status": "success"
                        }
                    except Exception as err:
                        print(f"❌ [Render Error]: {err}", flush=True)
                        response = {
                            "request_id": req_id,
                            "error": str(err),
                            "status": "error"
                        }

                    await ws.send(json.dumps(response))

        except Exception as e:
            print(f"🔴 [Connection lost/error]: {e}. Reconnecting in 5 seconds...", flush=True)
            await asyncio.sleep(5)

if __name__ == "__main__":
    asyncio.run(run_worker())

