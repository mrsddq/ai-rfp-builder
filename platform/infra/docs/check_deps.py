#!/usr/bin/env python3
try:
    import weasyprint, markdown, matplotlib
    print("OK")
except ImportError as e:
    print(f"MISSING: {e}")
