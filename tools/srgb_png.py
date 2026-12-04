#!/usr/bin/env python3
"""Makes a PNG game-ready: converts its colours from any embedded ICC profile to plain sRGB and writes it without a
profile. The game reads PNG values as sRGB and ignores profiles, so an image exported from Krita with its linear
profile (sRGB-elle-V2-g10) shows much darker in game (the WiseCore tab icon: #88511a in the file, #c1995a meant).

    tools/srgb_png.py "WiseCore/assets/WC Icon.png" WiseCore/Icons/WiseCore.png
"""
import io
import sys

from PIL import Image, ImageCms


def main(src, dst):
    im = Image.open(src)
    alpha = im.convert('RGBA').getchannel('A')
    rgb = im.convert('RGBA').convert('RGB')
    profile = im.info.get('icc_profile')
    if profile:
        source = ImageCms.ImageCmsProfile(io.BytesIO(profile))
        print('profile:', ImageCms.getProfileDescription(source).strip(), '-> sRGB')
        rgb = ImageCms.profileToProfile(rgb, source, ImageCms.createProfile('sRGB'), outputMode='RGB')
    else:
        print('no profile: values kept')
    out = rgb.convert('RGBA')
    out.putalpha(alpha)
    out.save(dst)
    print('written', dst, out.size, 'glyph box', alpha.getbbox())


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
