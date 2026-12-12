#!/usr/bin/env python3
"""循时（CycleClock）iOS 26 液态玻璃应用图标与双端自适应启动图生成脚本。

功能说明：
1. 将高精度 1024x1024 浅色/深色液态玻璃母图归档至 assets/branding/。
2. 生成 iOS 全尺寸 AppIcon（含 iOS 18+/26 深色模式变体）并更新 Contents.json。
3. 生成 Android 全分辨率 mipmap 图标与自适应图标（Adaptive Icon）。
4. 合成并配置 iOS 与 Android 双端浅/深色自适应原生启动图。
"""

import json
import os
from pathlib import Path
from typing import Optional

from PIL import Image, ImageDraw, ImageFilter, ImageFont

# 项目根目录与母图源路径
PROJECT_ROOT = Path(__file__).resolve().parent.parent
ARTIFACT_DIR = Path(
    "/Users/quanyipinghe/.gemini/antigravity/brain/"
    "3b45cf1d-4dd3-4cfa-aacd-6b948a6a9bef"
)
SOURCE_LIGHT = ARTIFACT_DIR / "app_icon_light_1797053135809.jpg"
SOURCE_DARK = ARTIFACT_DIR / "app_icon_dark_1797053149091.jpg"
BRANDING_DIR = PROJECT_ROOT / "assets" / "branding"

# 颜色常量（与 Flutter AppTheme 保持完全一致）
LIGHT_BG_HEX = "#F2F4F8"
DARK_BG_HEX = "#000000"
LIGHT_BG_RGB = (242, 244, 248)
DARK_BG_RGB = (0, 0, 0)
LIGHT_TEXT_PRIMARY = (17, 19, 24, 255)
LIGHT_TEXT_SECONDARY = (110, 118, 134, 255)
DARK_TEXT_PRIMARY = (247, 248, 250, 255)
DARK_TEXT_SECONDARY = (142, 147, 160, 255)

# iOS AppIcon 尺寸清单：(逻辑尺寸字符串, 倍率, 像素边长, 文件名, 设备类型)
IOS_ICON_SPECS = [
    ("20x20", "2x", 40, "Icon-App-20x20@2x.png", "iphone"),
    ("20x20", "3x", 60, "Icon-App-20x20@3x.png", "iphone"),
    ("29x29", "1x", 29, "Icon-App-29x29@1x.png", "iphone"),
    ("29x29", "2x", 58, "Icon-App-29x29@2x.png", "iphone"),
    ("29x29", "3x", 87, "Icon-App-29x29@3x.png", "iphone"),
    ("40x40", "2x", 80, "Icon-App-40x40@2x.png", "iphone"),
    ("40x40", "3x", 120, "Icon-App-40x40@3x.png", "iphone"),
    ("60x60", "2x", 120, "Icon-App-60x60@2x.png", "iphone"),
    ("60x60", "3x", 180, "Icon-App-60x60@3x.png", "iphone"),
    ("20x20", "1x", 20, "Icon-App-20x20@1x.png", "ipad"),
    ("20x20", "2x", 40, "Icon-App-20x20@2x.png", "ipad"),
    ("29x29", "1x", 29, "Icon-App-29x29@1x.png", "ipad"),
    ("29x29", "2x", 58, "Icon-App-29x29@2x.png", "ipad"),
    ("40x40", "1x", 40, "Icon-App-40x40@1x.png", "ipad"),
    ("40x40", "2x", 80, "Icon-App-40x40@2x.png", "ipad"),
    ("76x76", "1x", 76, "Icon-App-76x76@1x.png", "ipad"),
    ("76x76", "2x", 152, "Icon-App-76x76@2x.png", "ipad"),
    ("83.5x83.5", "2x", 167, "Icon-App-83.5x83.5@2x.png", "ipad"),
]

# Android mipmap 尺寸映射
ANDROID_MIPMAP_SIZES = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}

# Android 自适应图标前景尺寸（108dp 对应各密度像素）
ANDROID_ADAPTIVE_FG_SIZES = {
    "mipmap-mdpi": 108,
    "mipmap-hdpi": 162,
    "mipmap-xhdpi": 216,
    "mipmap-xxhdpi": 324,
    "mipmap-xxxhdpi": 432,
}


def load_font(size: int, bold: bool = True) -> ImageFont.FreeTypeFont:
    """加载 macOS 系统无衬线中文字体。"""
    candidates = (
        [
            "/System/Library/Fonts/STHeiti Medium.ttc",
            "/System/Library/Fonts/Supplemental/Arial Unicode.ttf",
        ]
        if bold
        else [
            "/System/Library/Fonts/STHeiti Light.ttc",
            "/System/Library/Fonts/Supplemental/Arial.ttf",
        ]
    )
    for path in candidates:
        if os.path.exists(path):
            return ImageFont.truetype(path, size=size)
    return ImageFont.load_default()


def prepare_master_icons() -> tuple[Image.Image, Image.Image]:
    """将源母图转换为无 Alpha 通道的 1024x1024 RGB PNG 并归档。"""
    BRANDING_DIR.mkdir(parents=True, exist_ok=True)
    light_out = BRANDING_DIR / "app_icon_light.png"
    dark_out = BRANDING_DIR / "app_icon_dark.png"

    light_src = SOURCE_LIGHT if SOURCE_LIGHT.exists() else light_out
    dark_src = SOURCE_DARK if SOURCE_DARK.exists() else dark_out

    light_img = (
        Image.open(light_src)
        .convert("RGB")
        .resize((1024, 1024), Image.Resampling.LANCZOS)
    )
    dark_img = (
        Image.open(dark_src)
        .convert("RGB")
        .resize((1024, 1024), Image.Resampling.LANCZOS)
    )

    light_img.save(light_out, format="PNG", optimize=True)
    dark_img.save(dark_out, format="PNG", optimize=True)
    print(f"已归档母图: {light_out} / {dark_out}")
    return light_img, dark_img


def create_rounded_icon(src: Image.Image, size: int, radius_ratio: float = 0.225) -> Image.Image:
    """生成带圆角遮罩的透明底图标（用于启动图徽章与传统 Android 图标）。"""
    resized = src.convert("RGBA").resize((size, size), Image.Resampling.LANCZOS)
    mask = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(mask)
    radius = int(size * radius_ratio)
    draw.rounded_rectangle((0, 0, size - 1, size - 1), radius=radius, fill=255)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(resized, (0, 0), mask)
    return out


def generate_ios_app_icons(light_img: Image.Image, dark_img: Image.Image) -> None:
    """生成 iOS 全尺寸 AppIcon 与支持浅/深色外观的 Contents.json。"""
    appicon_dir = (
        PROJECT_ROOT
        / "ios"
        / "Runner"
        / "Assets.xcassets"
        / "AppIcon.appiconset"
    )
    appicon_dir.mkdir(parents=True, exist_ok=True)

    written: set[str] = set()
    images_json: list[dict] = []

    for size_str, scale, px, filename, idiom in IOS_ICON_SPECS:
        if filename not in written:
            resized = light_img.resize((px, px), Image.Resampling.LANCZOS)
            resized.save(appicon_dir / filename, format="PNG", optimize=True)
            written.add(filename)
        images_json.append(
            {
                "size": size_str,
                "idiom": idiom,
                "filename": filename,
                "scale": scale,
            }
        )

    # 1024x1024 通用（浅色）与 iOS 18+/26 深色变体
    light_1024 = "Icon-App-1024x1024@1x.png"
    dark_1024 = "Icon-App-1024x1024@1x-dark.png"
    light_img.save(appicon_dir / light_1024, format="PNG", optimize=True)
    dark_img.save(appicon_dir / dark_1024, format="PNG", optimize=True)

    images_json.append(
        {
            "size": "1024x1024",
            "idiom": "ios-marketing",
            "filename": light_1024,
            "scale": "1x",
        }
    )
    images_json.append(
        {
            "appearances": [{"appearance": "luminosity", "value": "dark"}],
            "size": "1024x1024",
            "idiom": "ios-marketing",
            "platform": "ios",
            "filename": dark_1024,
            "scale": "1x",
        }
    )

    contents = {"images": images_json, "info": {"version": 1, "author": "xcode"}}
    (appicon_dir / "Contents.json").write_text(
        json.dumps(contents, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )
    print(f"已生成 iOS AppIcon（共 {len(written) + 2} 张）及 Contents.json")


def generate_android_icons(light_img: Image.Image) -> None:
    """生成 Android 传统 mipmap 图标与自适应图标（Adaptive Icon）。"""
    res_dir = PROJECT_ROOT / "android" / "app" / "src" / "main" / "res"

    # 1. 传统圆角 ic_launcher.png
    for folder, px in ANDROID_MIPMAP_SIZES.items():
        target_dir = res_dir / folder
        target_dir.mkdir(parents=True, exist_ok=True)
        rounded = create_rounded_icon(light_img, px, radius_ratio=0.22)
        rounded.save(target_dir / "ic_launcher.png", format="PNG", optimize=True)

    # 2. 自适应前景图（108dp 画布，中心安全区占比约 76% 保证不被裁切）
    for folder, px in ANDROID_ADAPTIVE_FG_SIZES.items():
        target_dir = res_dir / folder
        target_dir.mkdir(parents=True, exist_ok=True)
        canvas = Image.new("RGBA", (px, px), (14, 23, 42, 255))
        inner_size = int(px * 0.78)
        inner = light_img.convert("RGBA").resize(
            (inner_size, inner_size), Image.Resampling.LANCZOS
        )
        offset = (px - inner_size) // 2
        canvas.paste(inner, (offset, offset))
        canvas.save(
            target_dir / "ic_launcher_foreground.png",
            format="PNG",
            optimize=True,
        )

    # 3. 自适应图标 XML 配置
    anydpi_dir = res_dir / "mipmap-anydpi-v26"
    anydpi_dir.mkdir(parents=True, exist_ok=True)
    (anydpi_dir / "ic_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/ic_launcher_background" />\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
        "</adaptive-icon>\n",
        encoding="utf-8",
    )

    values_dir = res_dir / "values"
    values_dir.mkdir(parents=True, exist_ok=True)
    (values_dir / "ic_launcher_background.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        "<resources>\n"
        '    <color name="ic_launcher_background">#0E172A</color>\n'
        "</resources>\n",
        encoding="utf-8",
    )
    print("已生成 Android 全分辨率图标与 Adaptive Icon 配置")


def render_launch_logo(
    icon_src: Image.Image,
    is_dark: bool,
    width: int = 720,
    height: int = 900,
) -> Image.Image:
    """合成高清透明底启动图居中徽章（液态玻璃图标 + 极简品牌字样）。"""
    canvas = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    icon_size = int(width * 0.44)
    icon_x = (width - icon_size) // 2
    icon_y = int(height * 0.22)

    # 柔和环境投影
    shadow_layer = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    shadow_draw = ImageDraw.Draw(shadow_layer)
    shadow_color = (255, 159, 10, 48) if is_dark else (14, 23, 42, 42)
    shadow_radius = int(icon_size * 0.23)
    shadow_draw.rounded_rectangle(
        (
            icon_x,
            icon_y + 18,
            icon_x + icon_size,
            icon_y + icon_size + 18,
        ),
        radius=shadow_radius,
        fill=shadow_color,
    )
    shadow_layer = shadow_layer.filter(ImageFilter.GaussianBlur(radius=34))
    canvas.alpha_composite(shadow_layer)

    # 居中圆角液态玻璃图标徽章
    badge = create_rounded_icon(icon_src, icon_size, radius_ratio=0.23)
    canvas.alpha_composite(badge, (icon_x, icon_y))

    # 极细玻璃高光描边
    draw = ImageDraw.Draw(canvas)
    border_color = (255, 255, 255, 72) if is_dark else (255, 255, 255, 190)
    draw.rounded_rectangle(
        (icon_x, icon_y, icon_x + icon_size - 1, icon_y + icon_size - 1),
        radius=shadow_radius,
        outline=border_color,
        width=3,
    )

    # 品牌标题「循时」与副标题「CYCLECLOCK」
    title_font = load_font(size=int(width * 0.095), bold=True)
    sub_font = load_font(size=int(width * 0.036), bold=False)

    title_text = "循时"
    sub_text = "C Y C L E C L O C K"
    title_color = DARK_TEXT_PRIMARY if is_dark else LIGHT_TEXT_PRIMARY
    sub_color = DARK_TEXT_SECONDARY if is_dark else LIGHT_TEXT_SECONDARY

    title_bbox = draw.textbbox((0, 0), title_text, font=title_font)
    title_w = title_bbox[2] - title_bbox[0]
    title_y = icon_y + icon_size + int(height * 0.065)
    draw.text(
        ((width - title_w) // 2, title_y),
        title_text,
        font=title_font,
        fill=title_color,
    )

    sub_bbox = draw.textbbox((0, 0), sub_text, font=sub_font)
    sub_w = sub_bbox[2] - sub_bbox[0]
    sub_y = title_y + (title_bbox[3] - title_bbox[1]) + int(height * 0.024)
    draw.text(
        ((width - sub_w) // 2, sub_y),
        sub_text,
        font=sub_font,
        fill=sub_color,
    )

    return canvas


def generate_ios_launch_assets(light_logo: Image.Image, dark_logo: Image.Image) -> None:
    """生成 iOS LaunchImage（含浅/深色变体）、LaunchBackground 颜色集与 Storyboard。"""
    assets_dir = PROJECT_ROOT / "ios" / "Runner" / "Assets.xcassets"

    # 1. LaunchImage.imageset（逻辑尺寸 240x300）
    launch_dir = assets_dir / "LaunchImage.imageset"
    launch_dir.mkdir(parents=True, exist_ok=True)
    scales = [
        ("1x", (240, 300), "LaunchImage.png", "LaunchImage-dark.png"),
        ("2x", (480, 600), "LaunchImage@2x.png", "LaunchImage-dark@2x.png"),
        ("3x", (720, 900), "LaunchImage@3x.png", "LaunchImage-dark@3x.png"),
    ]
    images_json: list[dict] = []
    for scale, size, light_name, dark_name in scales:
        light_logo.resize(size, Image.Resampling.LANCZOS).save(
            launch_dir / light_name, format="PNG", optimize=True
        )
        dark_logo.resize(size, Image.Resampling.LANCZOS).save(
            launch_dir / dark_name, format="PNG", optimize=True
        )
        images_json.append(
            {"idiom": "universal", "filename": light_name, "scale": scale}
        )
        images_json.append(
            {
                "appearances": [{"appearance": "luminosity", "value": "dark"}],
                "idiom": "universal",
                "filename": dark_name,
                "scale": scale,
            }
        )

    (launch_dir / "Contents.json").write_text(
        json.dumps(
            {"images": images_json, "info": {"version": 1, "author": "xcode"}},
            indent=2,
        )
        + "\n",
        encoding="utf-8",
    )

    # 2. LaunchBackground.colorset（浅色 #F2F4F8 / 深色 #000000）
    color_dir = assets_dir / "LaunchBackground.colorset"
    color_dir.mkdir(parents=True, exist_ok=True)
    color_contents = {
        "colors": [
            {
                "color": {
                    "color-space": "srgb",
                    "components": {
                        "alpha": "1.000",
                        "blue": "0.973",
                        "green": "0.957",
                        "red": "0.949",
                    },
                },
                "idiom": "universal",
            },
            {
                "appearances": [{"appearance": "luminosity", "value": "dark"}],
                "color": {
                    "color-space": "srgb",
                    "components": {
                        "alpha": "1.000",
                        "blue": "0.000",
                        "green": "0.000",
                        "red": "0.000",
                    },
                },
                "idiom": "universal",
            },
        ],
        "info": {"author": "xcode", "version": 1},
    }
    (color_dir / "Contents.json").write_text(
        json.dumps(color_contents, indent=2) + "\n", encoding="utf-8"
    )

    # 3. 更新 LaunchScreen.storyboard 使用动态背景色与居中 LaunchImage
    storyboard_path = (
        PROJECT_ROOT / "ios" / "Runner" / "Base.lproj" / "LaunchScreen.storyboard"
    )
    storyboard_xml = """<?xml version="1.0" encoding="UTF-8"?>
<document type="com.apple.InterfaceBuilder3.CocoaTouch.Storyboard.XIB" version="3.0" toolsVersion="22505" targetRuntime="iOS.CocoaTouch" propertyAccessControl="none" useAutolayout="YES" launchScreen="YES" useTraitCollections="YES" colorMatched="YES" initialViewController="01J-lp-oVM">
    <device id="retina6_12" orientation="portrait" appearance="light"/>
    <dependencies>
        <deployment identifier="iOS"/>
        <plugIn identifier="com.apple.InterfaceBuilder.IBCocoaTouchPlugin" version="22504"/>
        <capability name="Named colors" minToolsVersion="9.0"/>
        <capability name="documents saved in the Xcode 8 format" minToolsVersion="8.0"/>
    </dependencies>
    <scenes>
        <!--View Controller-->
        <scene sceneID="EHf-IW-A2E">
            <objects>
                <viewController id="01J-lp-oVM" sceneMemberID="viewController">
                    <layoutGuides>
                        <viewControllerLayoutGuide type="top" id="Ydg-fD-yQy"/>
                        <viewControllerLayoutGuide type="bottom" id="xbc-2k-c8Z"/>
                    </layoutGuides>
                    <view key="view" contentMode="scaleToFill" id="Ze5-6b-2t3">
                        <rect key="frame" x="0.0" y="0.0" width="393" height="852"/>
                        <autoresizingMask key="autoresizingMask" widthSizable="YES" heightSizable="YES"/>
                        <subviews>
                            <imageView clipsSubviews="YES" userInteractionEnabled="NO" contentMode="scaleAspectFit" horizontalHuggingPriority="251" verticalHuggingPriority="251" image="LaunchImage" translatesAutoresizingMaskIntoConstraints="NO" id="YRO-k0-Ey4">
                                <rect key="frame" x="76.666666666666686" y="276" width="240" height="300"/>
                                <constraints>
                                    <constraint firstAttribute="width" constant="240" id="lch-w-240"/>
                                    <constraint firstAttribute="height" constant="300" id="lch-h-300"/>
                                </constraints>
                            </imageView>
                        </subviews>
                        <color key="backgroundColor" name="LaunchBackground"/>
                        <constraints>
                            <constraint firstItem="YRO-k0-Ey4" firstAttribute="centerX" secondItem="Ze5-6b-2t3" secondAttribute="centerX" id="1a2-6s-vTC"/>
                            <constraint firstItem="YRO-k0-Ey4" firstAttribute="centerY" secondItem="Ze5-6b-2t3" secondAttribute="centerY" id="4X2-HB-R7a"/>
                        </constraints>
                    </view>
                </viewController>
                <placeholder placeholderIdentifier="IBFirstResponder" id="iYj-Kq-Ea1" userLabel="First Responder" sceneMemberID="firstResponder"/>
            </objects>
            <point key="canvasLocation" x="53" y="375"/>
        </scene>
    </scenes>
    <resources>
        <image name="LaunchImage" width="240" height="300"/>
        <namedColor name="LaunchBackground">
            <color red="0.94900000095367432" green="0.9570000171661377" blue="0.97299998998641968" alpha="1" colorSpace="custom" customColorSpace="sRGB"/>
        </namedColor>
    </resources>
</document>
"""
    storyboard_path.write_text(storyboard_xml, encoding="utf-8")
    print("已生成 iOS 自适应启动图与 LaunchScreen.storyboard")


def generate_android_launch_assets(
    light_logo: Image.Image, dark_logo: Image.Image
) -> None:
    """生成 Android 浅/深色自适应启动图资源与 XML。"""
    res_dir = PROJECT_ROOT / "android" / "app" / "src" / "main" / "res"

    # 输出高密度启动徽章图
    light_logo_dir = res_dir / "drawable-xxhdpi"
    dark_logo_dir = res_dir / "drawable-night-xxhdpi"
    light_logo_dir.mkdir(parents=True, exist_ok=True)
    dark_logo_dir.mkdir(parents=True, exist_ok=True)
    light_logo.resize((520, 650), Image.Resampling.LANCZOS).save(
        light_logo_dir / "launch_logo.png", format="PNG", optimize=True
    )
    dark_logo.resize((520, 650), Image.Resampling.LANCZOS).save(
        dark_logo_dir / "launch_logo.png", format="PNG", optimize=True
    )

    light_xml = (
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<layer-list xmlns:android="http://schemas.android.com/apk/res/android">\n'
        f'    <item>\n        <color android:color="{LIGHT_BG_HEX}" />\n    </item>\n'
        "    <item>\n"
        "        <bitmap\n"
        '            android:gravity="center"\n'
        '            android:src="@drawable/launch_logo" />\n'
        "    </item>\n"
        "</layer-list>\n"
    )
    dark_xml = (
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<layer-list xmlns:android="http://schemas.android.com/apk/res/android">\n'
        f'    <item>\n        <color android:color="{DARK_BG_HEX}" />\n    </item>\n'
        "    <item>\n"
        "        <bitmap\n"
        '            android:gravity="center"\n'
        '            android:src="@drawable/launch_logo" />\n'
        "    </item>\n"
        "</layer-list>\n"
    )

    for folder in ("drawable", "drawable-v21"):
        d = res_dir / folder
        d.mkdir(parents=True, exist_ok=True)
        (d / "launch_background.xml").write_text(light_xml, encoding="utf-8")

    for folder in ("drawable-night", "drawable-night-v21"):
        d = res_dir / folder
        d.mkdir(parents=True, exist_ok=True)
        (d / "launch_background.xml").write_text(dark_xml, encoding="utf-8")

    print("已生成 Android 浅/深色自适应启动图资源")


def generate_launch_previews(
    light_logo: Image.Image, dark_logo: Image.Image
) -> None:
    """生成浅/深色启动图完整手机预览图用于验收展示。"""
    for name, bg_rgb, logo in [
        ("launch_preview_light.png", LIGHT_BG_RGB, light_logo),
        ("launch_preview_dark.png", DARK_BG_RGB, dark_logo),
    ]:
        preview = Image.new("RGBA", (1179, 2556), (*bg_rgb, 255))
        scaled = logo.resize((720, 900), Image.Resampling.LANCZOS)
        px = (preview.width - scaled.width) // 2
        py = (preview.height - scaled.height) // 2
        preview.alpha_composite(scaled, (px, py))
        preview.convert("RGB").save(BRANDING_DIR / name, format="PNG")
        if ARTIFACT_DIR.exists():
            preview.convert("RGB").save(ARTIFACT_DIR / name, format="PNG")
    print("已生成启动图浅/深色预览图")


def main() -> None:
    """执行全量品牌视觉资源生成流水线。"""
    light_img, dark_img = prepare_master_icons()
    generate_ios_app_icons(light_img, dark_img)
    generate_android_icons(light_img)

    light_logo = render_launch_logo(light_img, is_dark=False)
    dark_logo = render_launch_logo(dark_img, is_dark=True)
    generate_ios_launch_assets(light_logo, dark_logo)
    generate_android_launch_assets(light_logo, dark_logo)
    generate_launch_previews(light_logo, dark_logo)
    print("全部图标与启动图资源生成完成！")


if __name__ == "__main__":
    main()
