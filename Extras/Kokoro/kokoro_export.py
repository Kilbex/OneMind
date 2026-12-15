#!/usr/bin/env python3
"""
Export Kokoro vocab and voice embeddings to Swift-readable formats.
"""
import argparse
import json
import os
import struct
import torch
import numpy as np

def export_vocab(vocab_pt_path, output_json_path):
    """Export vocab from .pt to JSON format."""
    data = torch.load(vocab_pt_path, weights_only=True)
    vocab = data.get('vocab', data) if isinstance(data, dict) else data

    if isinstance(vocab, dict):
        # Ensure all keys are strings and values are ints
        vocab_dict = {str(k): int(v) for k, v in vocab.items()}
    else:
        raise ValueError(f"Unexpected vocab type: {type(vocab)}")

    with open(output_json_path, 'w', encoding='utf-8') as f:
        json.dump(vocab_dict, f, ensure_ascii=False, indent=2)

    print(f"Exported vocab to {output_json_path} ({len(vocab_dict)} entries)")
    return vocab_dict

def export_voice_embedding(voice_pt_path, output_bin_path):
    """
    Export voice embedding from .pt to binary format for Swift.

    Binary format:
    - 4 bytes: dim0 (int32)
    - 4 bytes: dim1 (int32)
    - 4 bytes: dim2 (int32)
    - Rest: float32 data in row-major order
    """
    tensor = torch.load(voice_pt_path, weights_only=True)

    if isinstance(tensor, dict):
        # Some voice files might be dicts
        tensor = tensor.get('embedding', tensor.get('voice', list(tensor.values())[0]))

    if isinstance(tensor, torch.Tensor):
        tensor = tensor.cpu().numpy()

    # Ensure float32
    tensor = tensor.astype(np.float32)

    # Get shape - should be [510, 1, 256] or similar
    shape = tensor.shape
    if len(shape) == 3:
        dim0, dim1, dim2 = shape
    elif len(shape) == 2:
        dim0, dim1 = shape
        dim2 = 1
        tensor = tensor.reshape(dim0, 1, dim2)
    else:
        raise ValueError(f"Unexpected tensor shape: {shape}")

    with open(output_bin_path, 'wb') as f:
        # Write header
        f.write(struct.pack('<iii', dim0, dim1, dim2))
        # Write data
        f.write(tensor.tobytes())

    print(f"Exported voice embedding to {output_bin_path}")
    print(f"  Shape: [{dim0}, {dim1}, {dim2}]")
    print(f"  Size: {os.path.getsize(output_bin_path)} bytes")

def export_voice_embedding_json(voice_pt_path, output_json_path):
    """
    Export voice embedding from .pt to JSON format (for debugging/small files).
    Note: This creates large files, prefer binary format for production.
    """
    tensor = torch.load(voice_pt_path, weights_only=True)

    if isinstance(tensor, dict):
        tensor = tensor.get('embedding', tensor.get('voice', list(tensor.values())[0]))

    if isinstance(tensor, torch.Tensor):
        tensor = tensor.cpu().numpy()

    tensor = tensor.astype(np.float32)
    shape = tensor.shape

    data = {
        'shape': list(shape),
        'data': tensor.flatten().tolist()
    }

    with open(output_json_path, 'w') as f:
        json.dump(data, f)

    print(f"Exported voice embedding to {output_json_path}")
    print(f"  Shape: {shape}")

def main():
    parser = argparse.ArgumentParser(description='Export Kokoro files for Swift')
    parser.add_argument('--vocab', type=str, help='Path to kokoro_vocab.pt')
    parser.add_argument('--voice', type=str, help='Path to voice .pt file')
    parser.add_argument('--voice-dir', type=str, help='Directory with voice .pt files')
    parser.add_argument('--output-dir', type=str, required=True, help='Output directory')
    parser.add_argument('--format', type=str, choices=['bin', 'json'], default='bin',
                        help='Output format for voice embeddings')

    args = parser.parse_args()

    os.makedirs(args.output_dir, exist_ok=True)

    # Export vocab
    if args.vocab:
        vocab_out = os.path.join(args.output_dir, 'vocab.json')
        export_vocab(args.vocab, vocab_out)

    # Export single voice
    if args.voice:
        name = os.path.splitext(os.path.basename(args.voice))[0]
        if args.format == 'bin':
            voice_out = os.path.join(args.output_dir, 'voices', f'{name}.bin')
            os.makedirs(os.path.dirname(voice_out), exist_ok=True)
            export_voice_embedding(args.voice, voice_out)
        else:
            voice_out = os.path.join(args.output_dir, 'voices', f'{name}.json')
            os.makedirs(os.path.dirname(voice_out), exist_ok=True)
            export_voice_embedding_json(args.voice, voice_out)

    # Export all voices in directory
    if args.voice_dir:
        voices_out_dir = os.path.join(args.output_dir, 'voices')
        os.makedirs(voices_out_dir, exist_ok=True)

        for filename in os.listdir(args.voice_dir):
            if filename.endswith('.pt'):
                voice_path = os.path.join(args.voice_dir, filename)
                name = os.path.splitext(filename)[0]
                if args.format == 'bin':
                    voice_out = os.path.join(voices_out_dir, f'{name}.bin')
                    export_voice_embedding(voice_path, voice_out)
                else:
                    voice_out = os.path.join(voices_out_dir, f'{name}.json')
                    export_voice_embedding_json(voice_path, voice_out)

if __name__ == '__main__':
    main()
