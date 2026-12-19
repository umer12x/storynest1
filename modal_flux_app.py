"""
StoryNest FLUX.1-schnell Cloud Generator on Modal
=================================================
Deploys state-of-the-art FLUX.1-schnell model on Modal:
- Model: YuCollection/FLUX.1-schnell-Diffusers (ungated 12B DiT)
- Quality: 12B parameter Diffusion Transformer (SOTA 2024-2026)
- Steps: 4 steps (~3s inference)
- Aspect Ratio: Native landscape (1024x576, 16:9 widescreen) matching mobile screen
- Framing: White storybook paper border with soft feathered watercolor vignette
"""

import io
import base64
import modal

flux_image = (
    modal.Image.debian_slim(python_version="3.11")
    .apt_install("git")
    .pip_install(
        "torch",
        "transformers>=4.44.0",
        "accelerate>=0.33.0",
        "safetensors",
        "diffusers>=0.30.0",
        "sentencepiece",
        "fastapi[standard]",
        "pillow",
        "numpy",
        "huggingface_hub[hf_transfer]>=0.24.0",
    )
    .env({"HF_HUB_ENABLE_HF_TRANSFER": "1"})
)

app = modal.App("storynest-flux-schnell", image=flux_image)
flux_volume = modal.Volume.from_name("flux-model-cache", create_if_missing=True)

@app.cls(
    gpu="A100",            # 40GB A100 GPU for fast SOTA inference
    volumes={"/root/.cache/huggingface": flux_volume},
    scaledown_window=120,   # Stays warm for 2 minutes after request, then sleeps
    timeout=600,
)
class FluxModel:
    @modal.enter()
    def load_pipeline(self):
        import torch
        from diffusers import FluxPipeline

        print("🚀 [Modal] Loading FLUX.1-schnell pipeline onto GPU...")
        self.pipe = FluxPipeline.from_pretrained(
            "YuCollection/FLUX.1-schnell-Diffusers",
            torch_dtype=torch.bfloat16,
        )

        total_vram = torch.cuda.get_device_properties(0).total_memory
        if total_vram < 30 * (1024**3):
            print("⚠️ [Modal] VRAM < 30GB, enabling model CPU offload...")
            self.pipe.enable_model_cpu_offload()
        else:
            print(f"⚡ [Modal] VRAM is {round(total_vram / 1024**3, 1)}GB, moving entire pipeline to CUDA...")
            self.pipe.to("cuda")

        print("✅ [Modal] FLUX.1-schnell ready for high-fidelity generation!")

    @modal.asgi_app()
    def web(self):
        import time
        import torch
        import numpy as np
        from PIL import Image, ImageFilter
        from fastapi import FastAPI
        from fastapi.middleware.cors import CORSMiddleware

        web_app = FastAPI(title="StoryNest FLUX.1-schnell")

        web_app.add_middleware(
            CORSMiddleware,
            allow_origins=["*"],
            allow_credentials=True,
            allow_methods=["*"],
            allow_headers=["*"],
        )

        def apply_storybook_white_border(raw_img: Image.Image, border_px: int = 20) -> Image.Image:
            """
            Preserves the entire rich, colorful, fully-painted artwork,
            and adds a clean white picture-book border ONLY around the outer perimeter edges.
            """
            w, h = raw_img.size
            # Clean white paper canvas
            canvas = Image.new("RGB", (w, h), (255, 255, 255))

            # Inset artwork slightly to create clean white border around the outer edges
            inner_w = w - (border_px * 2)
            inner_h = h - (border_px * 2)
            offset_x = border_px
            offset_y = border_px

            art_resized = raw_img.resize((inner_w, inner_h), Image.Resampling.LANCZOS)

            # Narrow, subtle 6px softening ONLY at the outer boundary line
            fade = 6
            mask_arr = np.ones((inner_h, inner_w), dtype=np.float32)
            for i in range(fade):
                val = (i / fade) ** 1.0
                mask_arr[i, :] *= val
                mask_arr[inner_h - 1 - i, :] *= val
                mask_arr[:, i] *= val
                mask_arr[:, inner_w - 1 - i] *= val

            mask_img = Image.fromarray((mask_arr * 255).astype(np.uint8))
            canvas.paste(art_resized, (offset_x, offset_y), mask_img)
            return canvas

        @web_app.get("/")
        @web_app.get("/health")
        def health():
            return {
                "status": "ok",
                "model": "FLUX.1-schnell",
                "service": "StoryNest FLUX Cloud GPU",
                "gpu": "A100"
            }

        @web_app.post("/generate")
        @web_app.post("/")
        def generate(data: dict):
            raw_prompt = data.get("prompt", "A cute fairytale illustration for children")

            # Enhanced prompt: FULL rich background scenery, classic watercolor storybook art, NO empty white inside!
            enhanced_prompt = (
                f"{raw_prompt}, full detailed children's storybook illustration, "
                f"classic watercolor and colored pencil art style, rich fully-painted background scenery, "
                f"lush environmental details, vibrant warm colors, beautiful children's book plate"
            )

            # Device landscape resolution (16:9 widescreen, multiples of 16)
            width = int(data.get("width", 1024))
            height = int(data.get("height", 576))
            width = (width // 16) * 16
            height = (height // 16) * 16

            steps = int(data.get("num_inference_steps", 4))
            if steps < 4:
                steps = 4

            start_time = time.time()
            with torch.inference_mode():
                image = self.pipe(
                    prompt=enhanced_prompt,
                    width=width,
                    height=height,
                    num_inference_steps=steps,
                    guidance_scale=0.0,
                    max_sequence_length=256,
                ).images[0]

            # Apply clean white border around edges only
            framed_image = apply_storybook_white_border(image, border_px=20)

            # Convert to base64 JPEG
            buffered = io.BytesIO()
            framed_image.save(buffered, format="JPEG", quality=90)
            img_b64 = base64.b64encode(buffered.getvalue()).decode("utf-8")
            elapsed = time.time() - start_time

            return {
                "success": True,
                "status": "success",
                "image_base64": img_b64,
                "image": img_b64,
                "inference_time": elapsed,
                "model": "FLUX.1-schnell"
            }

        return web_app
