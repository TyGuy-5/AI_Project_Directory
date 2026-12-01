import os
import requests
import gc
import time

# 1. Configuration
OLLAMA_URL = "http://localhost:11434/api/generate"
MODEL_NAME = "m4-editor"
OUTPUT_FILE = "M4_Final_Master_Fixed.md"
CHUNK_SIZE = 2500  # Reduced size to prevent hardware "choking"

def process_and_combine():
    # Find files
    all_files = sorted([f for f in os.listdir('.') if f.endswith('.md') and f.lower().startswith('chapter')])
    
    if not all_files:
        print("Error: No chapter files found.")
        return

    # Wipe/Create the master file
    with open(OUTPUT_FILE, 'w', encoding='utf-8') as master:
        master.write("# M4: Silicon Logic to Unitary Theorem\n\n")

    for filename in all_files:
        print(f"\n>>> PROCESSING: {filename}")
        with open(filename, 'r', encoding='utf-8') as f:
            content = f.read()
        
        total_chars = len(content)
        pointer = 0
        segment_count = 1

        while pointer < total_chars:
            end_pointer = min(pointer + CHUNK_SIZE, total_chars)
            segment = content[pointer:end_pointer]
            
            print(f"  [{filename}] Segment {segment_count} ({round(pointer/total_chars*100)}%)", end="\r")

            payload = {
                "model": MODEL_NAME,
                "prompt": f"FIX THIS DOCUMENT SEGMENT:\n\n{segment}",
                "stream": False,
                "options": {
                    "num_ctx": 4096, # Reduced context window for speed
                    "temperature": 0.1
                }
            }

            try:
                # INCREASED TIMEOUT to 300 seconds (5 minutes)
                response = requests.post(OLLAMA_URL, json=payload, timeout=300)
                response.raise_for_status()
                fixed_text = response.json().get('response', '')

                with open(OUTPUT_FILE, 'a', encoding='utf-8') as master:
                    master.write(fixed_text + "\n")

                pointer = end_pointer
                segment_count += 1
                del response
                gc.collect()

            except requests.exceptions.Timeout:
                print(f"\n  [Timeout] Model is struggling with this segment. Shrinking size and retrying...")
                # Dynamic adjustment: if it timeouts, try an even smaller slice
                pointer = pointer # stay at same spot
                # The next loop will use the same pointer but we can force it smaller:
                time.sleep(10) # Let the Mac cool down
                continue
            except Exception as e:
                print(f"\n  [Error]: {e}")
                time.sleep(5)
                continue
        
        print(f"\nDone with {filename}")

if __name__ == "__main__":
    process_and_combine()