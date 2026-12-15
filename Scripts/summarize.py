#!/usr/bin/env python3
"""Generate a summary from chat messages provided as JSON on stdin."""

import json
import os
import sys
from contextlib import redirect_stdout
from io import StringIO


def generate_summary(model_dir, messages):
    os.environ["TOKENIZERS_PARALLELISM"] = "false"
    import mlx.core as mx
    from mlx_lm import generate, load

    mx.set_default_device(mx.gpu)
    model, tokenizer = load(model_dir)
    prompt = tokenizer.apply_chat_template(messages, tokenize=False, add_generation_prompt=True)
    return generate(model, tokenizer, prompt=prompt, max_tokens=400, verbose=False).strip()


if __name__ == "__main__":
    try:
        with redirect_stdout(StringIO()):
            summary = generate_summary(sys.argv[1], json.load(sys.stdin))
        if not summary:
            raise ValueError("The model returned an empty summary.")
        print(json.dumps({"success": True, "summary": summary}))
    except Exception as error:
        print(json.dumps({"success": False, "error": str(error)}))
        sys.exit(1)
