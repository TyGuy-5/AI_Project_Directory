import os
import requests
import json
import gc

# 1. Configuration
OLLAMA_URL = "http://localhost:11434/api/generate"
MODEL_NAME = "m4-editor"
# Match the filename you just provided
INPUT_FILE = "combined_Chapter_01_Silicon_Logic.md" 
OUTPUT_FILE = "M4_Full_Manual_FIXED.md"
CHUNK_SIZE = 4000  # Characters per segment

def run_self_iterating_review():
    if not os.path.exists(INPUT_FILE):
        print(f"Error: {INPUT_FILE} not found. Ensure it is in the same folder.")
        return

    with open(INPUT_FILE, 'r', encoding='utf-8') as f:
        full_text = f.read()

    total_chars = len(full_text)
    pointer = 0
    segment_count = 1
    
    # Reset output file
    with open(OUTPUT_FILE, 'w', encoding='utf-8') as f:
        f.write("")

    print(f"--- DeepSeek M4-Editor Engaged ---")
    print(f"Target: {INPUT_FILE} ({total_chars} chars)")

    while pointer < total_chars:
        # Determine chunk boundaries
        end_pointer = min(pointer + CHUNK_SIZE, total_chars)
        segment = full_text[pointer:end_pointer]
        
        print(f"[{segment_count}] Processing segment... ({round(pointer/total_chars*100)}%)")

        # Payload - Note: we do NOT include 'context' 
        # This is the "clearing the cache" part to keep speed high.
        payload = {
            "model": MODEL_NAME,
            "prompt": f"FIX THIS DOCUMENT SEGMENT (LaTeX/YAML/C++):\n\n{segment}",
            "stream": False,
            "options": {
                "num_ctx": 16384,
                "temperature": 0.1
            }
        }

        try:
            response = requests.post(OLLAMA_URL, json=payload)
            response.raise_for_status()
            
            # Clean up the response (Ollama returns JSON)
            fixed_text = response.json().get('response', '')

            # Save progress immediately
            with open(OUTPUT_FILE, 'a', encoding='utf-8') as f:
                f.write(fixed_text + "\n")

            # Advance pointers and clear RAM
            pointer = end_pointer
            segment_count += 1
            del response
            gc.collect() 

        except Exception as e:
            print(f"Error at segment {segment_count}: {e}")
            break

    print(f"\n--- MISSION COMPLETE ---")
    print(f"Your cleaned document is ready: {OUTPUT_FILE}")

if __name__ == "__main__":
    run_self_iterating_review()