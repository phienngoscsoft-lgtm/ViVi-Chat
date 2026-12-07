import os
import math
import struct

def generate_viber_style_ting_ting(filename, duration=0.25, sample_rate=44100):
    num_samples = int(duration * sample_rate)
    num_channels = 2
    bytes_per_sample = 2  # 16-bit
    data_size = num_samples * num_channels * bytes_per_sample
    file_size = 36 + data_size
    
    header = struct.pack(
        '<4sI4s4sIHHIIHH4sI',
        b'RIFF',
        file_size,
        b'WAVE',
        b'fmt ',
        16,  # Subchunk1Size
        1,   # AudioFormat (PCM)
        num_channels,
        sample_rate,
        sample_rate * num_channels * bytes_per_sample,
        num_channels * bytes_per_sample,
        bytes_per_sample * 8,
        b'data',
        data_size
    )
    
    # Viber style "ting-ting" - two rapid, very short, high-pitched crisp notes
    # G6 (1567.98 Hz) and C7 (2093.00 Hz) played in rapid succession (0.07s gap)
    notes = [
        {"freq": 1567.98, "start": 0.0, "decay": 48.0},  # First "ting" (fast decay)
        {"freq": 2093.00, "start": 0.07, "decay": 42.0}  # Second "ting" (slightly higher, fast decay)
    ]
    
    samples = bytearray()
    
    for i in range(num_samples):
        t = float(i) / sample_rate
        mixed_val = 0.0
        
        for note in notes:
            note_t = t - note["start"]
            if note_t >= 0:
                # Instant attack (2ms) for a sharp, clean bubble sound
                attack = min(1.0, note_t / 0.002)
                decay = math.exp(-note["decay"] * note_t)
                
                freq = note["freq"]
                # Clean, pure bell-like sound with tiny 2nd harmonic
                val = (
                    math.sin(2.0 * math.pi * freq * note_t) +
                    0.12 * math.sin(2.0 * math.pi * 2 * freq * note_t)
                )
                mixed_val += val * decay * attack
                
        # Master volume scale and clipping protection
        sample_val = int(mixed_val * 0.38 * 32767.0)
        sample_val = max(-32768, min(32767, sample_val))
        
        packed = struct.pack('<h', sample_val)
        samples.extend(packed) # Left
        samples.extend(packed) # Right
        
    os.makedirs(os.path.dirname(filename), exist_ok=True)
    with open(filename, 'wb') as f:
        f.write(header)
        f.write(samples)
    print(f"Generated Viber-style ting-ting sound at {filename} successfully.")

if __name__ == '__main__':
    target = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../chat_frontend/assets/sounds/message_notification.wav')
    generate_viber_style_ting_ting(target)
