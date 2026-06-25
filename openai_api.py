import os
import json
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
from fastapi.middleware.cors import CORSMiddleware
from openai import AsyncOpenAI
from supabase import create_client, Client
from dotenv import load_dotenv

load_dotenv()

app = FastAPI(title="StoryNest OpenAI API")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Initialize OpenAI
openai_api_key = os.getenv("OPENAI_API_KEY", "your-openai-api-key-here")
openai_client = AsyncOpenAI(api_key=openai_api_key)

# Initialize Supabase
supabase_url = os.getenv("SUPABASE_URL", "your-supabase-url")
supabase_key = os.getenv("SUPABASE_ANON_KEY", "your-supabase-key")
supabase: Client = create_client(supabase_url, supabase_key)

class StoryRequest(BaseModel):
    prompt: str
    child_age: int
    gender: str
    favorite_theme: str
    reading_level: str
    child_id: str
    parent_id: str

@app.post("/api/story/generate")
async def generate_story(req: StoryRequest):
    try:
        # 1. Generate Story using OpenAI
        system_prompt = f"""You are a professional children's storyteller. 
Write a fun, engaging, and highly imaginative short story.
The vocabulary and tone MUST be perfectly suited for a {req.child_age}-year-old {req.gender} with a {req.reading_level} reading level.
They love {req.favorite_theme}, so try to weave that vibe into the story if possible.

You MUST pre-split all story content (both introduction and continuations) into short, premium pages (cards) with a MAXIMUM of 2 sentences per page/card.
This is critical for a pleasant children's picture-book reading experience. 

You MUST also provide a dynamic set of choices for the child to choose from. 
Based on the narrative's context, suspense, and branch points, provide between 2 and 4 options (e.g., could be 2 options for a simple choice, or 3 or 4 options for a more exciting crossroad).

You MUST output your response in valid JSON format exactly matching this structure:
{{
  "title": "A fun title for the story",
  "introduction_pages": [
    "Page 1 text (max 2 sentences)",
    "Page 2 text (max 2 sentences)",
    "Page 3 text (max 2 sentences)"
  ],
  "choices": [
    {{
      "option_text": "First choice option text (e.g., 'Explore the dusty attic')",
      "continuation_pages": [
        "Page 1 of first path continuation (max 2 sentences)",
        "Page 2 of first path continuation (max 2 sentences)"
      ]
    }},
    {{
      "option_text": "Second choice option text (e.g., 'Run out into the sunny garden')",
      "continuation_pages": [
        "Page 1 of second path continuation (max 2 sentences)",
        "Page 2 of second path continuation (max 2 sentences)"
      ]
    }},
    {{
      "option_text": "Third choice option text (optional, e.g., 'Ask the funny talking owl for help')",
      "continuation_pages": [
        "Page 1 of third path continuation (max 2 sentences)",
        "Page 2 of third path continuation (max 2 sentences)"
      ]
    }}
  ]
}}"""

        response = await openai_client.chat.completions.create(
            model="gpt-4o-mini", # Using the requested model
            response_format={ "type": "json_object" },
            messages=[
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": f"Write an interactive branching story about: {req.prompt}"}
            ],
            max_tokens=1500,
            temperature=0.7
        )

        full_text = response.choices[0].message.content.strip()
        
        # Parse JSON
        story_data = json.loads(full_text)
        title = story_data.get("title", "A New Adventure")
        introduction_pages = story_data.get("introduction_pages", [])
        choices = story_data.get("choices", [])

        # For the database, we save the entire JSON as content for now
        db_content = json.dumps(story_data)

        # 2. Save Story to Supabase Database
        db_response = supabase.table("stories").insert({
            "child_id": req.child_id,
            "parent_id": req.parent_id,
            "title": title,
            "content": db_content,
            "prompt": req.prompt
        }).execute()

        return {
            "success": True,
            "title": title,
            "introduction_pages": introduction_pages,
            "choices": choices,
            "story_id": db_response.data[0]['id'] if db_response.data else None
        }

    except Exception as e:
        print(f"Error generating story: {e}")
        raise HTTPException(status_code=500, detail=str(e))

if __name__ == "__main__":
    import uvicorn
    uvicorn.run("openai_api:app", host="0.0.0.0", port=8090, reload=True)
