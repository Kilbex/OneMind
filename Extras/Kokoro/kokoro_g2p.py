#!/usr/bin/env python3
"""
Kokoro G2P (Grapheme-to-Phoneme) Helper Script for Swift Integration

This script handles text-to-phoneme conversion for Chinese and English text.
It outputs JSON with phonemes and tokens that Swift can use directly.
"""
import argparse
import json
import sys
import os

# Add kokoro path
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import torch

def load_vocab(vocab_path):
    """Load vocabulary from kokoro_vocab.pt or JSON file."""
    if vocab_path.endswith('.pt'):
        data = torch.load(vocab_path, weights_only=True)
        return data.get('vocab', data)
    elif vocab_path.endswith('.json'):
        with open(vocab_path, 'r', encoding='utf-8') as f:
            return json.load(f)
    raise ValueError(f"Unknown vocab format: {vocab_path}")

def phonemes_to_tokens(phonemes, vocab):
    """Convert phoneme string to token IDs."""
    tokens = [0]  # BOS token
    for p in phonemes:
        if p in vocab:
            tokens.append(vocab[p])
    tokens.append(0)  # EOS token
    return tokens

def detect_language(text):
    """Detect if text is primarily Chinese or English."""
    chinese_count = sum(1 for c in text if '\u4e00' <= c <= '\u9fff')
    total_alpha = sum(1 for c in text if c.isalpha() or '\u4e00' <= c <= '\u9fff')
    if total_alpha == 0:
        return 'en'
    return 'zh' if chinese_count / total_alpha > 0.3 else 'en'

def g2p_chinese(text):
    """Convert Chinese text to phonemes using misaki."""
    try:
        from misaki import zh
        g2p = zh.ZHG2P(version=None)
        phonemes, _ = g2p(text)
        return phonemes
    except ImportError:
        # Fallback: try kokoro pipeline
        try:
            from kokoro import KPipeline
            pipeline = KPipeline(lang_code='z', model=False, repo_id='hexgrad/Kokoro-82M')
            results = list(pipeline(text, voice=None))
            if results:
                return ' '.join(r.phonemes for r in results if r.phonemes)
        except Exception:
            pass
    return text

def g2p_english(text):
    """Convert English text to phonemes using misaki."""
    try:
        from misaki import en
        g2p = en.G2P(trf=False, british=False, unk='')
        _, tokens = g2p(text)
        phonemes = ''.join(t.phonemes + (' ' if t.whitespace else '') for t in tokens if t.phonemes)
        return phonemes.strip()
    except ImportError:
        # Fallback: try kokoro pipeline
        try:
            from kokoro import KPipeline
            pipeline = KPipeline(lang_code='a', model=False, repo_id='hexgrad/Kokoro-82M')
            results = list(pipeline(text, voice=None))
            if results:
                return ' '.join(r.phonemes for r in results if r.phonemes)
        except Exception:
            pass
    return text

def split_text_into_chunks(text, max_phoneme_length=500):
    """Split text into chunks that won't exceed phoneme length limit."""
    import re

    # Split on sentence boundaries
    sentences = re.split(r'([.!?。！？]+)', text)

    chunks = []
    current_chunk = ""

    for i in range(0, len(sentences), 2):
        sentence = sentences[i]
        if i + 1 < len(sentences):
            sentence += sentences[i + 1]

        sentence = sentence.strip()
        if not sentence:
            continue

        # Estimate: Chinese ~1.5 phonemes per char, English ~3 phonemes per word
        if len(current_chunk) + len(sentence) <= 300:  # Conservative estimate
            current_chunk += " " + sentence if current_chunk else sentence
        else:
            if current_chunk:
                chunks.append(current_chunk.strip())
            current_chunk = sentence

    if current_chunk:
        chunks.append(current_chunk.strip())

    return chunks if chunks else [text]

def process_text(text, vocab_path, lang=None):
    """Process text and return phonemes and tokens for each chunk."""
    vocab = load_vocab(vocab_path)

    if lang is None:
        lang = detect_language(text)

    chunks = split_text_into_chunks(text)
    results = []

    for chunk in chunks:
        if not chunk.strip():
            continue

        # Convert to phonemes based on language
        if lang == 'zh':
            phonemes = g2p_chinese(chunk)
        else:
            phonemes = g2p_english(chunk)

        # Truncate if too long
        if len(phonemes) > 510:
            phonemes = phonemes[:510]

        # Convert phonemes to tokens
        tokens = phonemes_to_tokens(phonemes, vocab)

        results.append({
            'text': chunk,
            'phonemes': phonemes,
            'tokens': tokens,
            'language': lang
        })

    return results

def main():
    parser = argparse.ArgumentParser(description='Kokoro G2P Helper')
    parser.add_argument('--text', type=str, help='Input text')
    parser.add_argument('--text-file', type=str, help='Input text file')
    parser.add_argument('--vocab', type=str, required=True, help='Path to vocab file (.pt or .json)')
    parser.add_argument('--lang', type=str, choices=['zh', 'en'], help='Force language (auto-detect if not specified)')
    parser.add_argument('--output', type=str, help='Output JSON file (stdout if not specified)')

    args = parser.parse_args()

    # Get input text
    if args.text_file:
        with open(args.text_file, 'r', encoding='utf-8') as f:
            text = f.read()
    elif args.text:
        text = args.text
    else:
        # Read from stdin
        text = sys.stdin.read()

    text = text.strip()
    if not text:
        print(json.dumps({'error': 'No input text provided'}))
        sys.exit(1)

    try:
        results = process_text(text, args.vocab, args.lang)
        output = {
            'success': True,
            'chunks': results
        }
    except Exception as e:
        output = {
            'success': False,
            'error': str(e)
        }

    output_json = json.dumps(output, ensure_ascii=False, indent=2)

    if args.output:
        with open(args.output, 'w', encoding='utf-8') as f:
            f.write(output_json)
    else:
        print(output_json)

if __name__ == '__main__':
    main()
