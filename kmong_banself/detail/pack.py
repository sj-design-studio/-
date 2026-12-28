#!/usr/bin/env python3
"""크몽에 올릴 이미지를 한 묶음(zip)으로 만든다. 채팅으로 사진을 보내면 긴 이미지가 압축돼 깨지므로 파일로 넘기기 위한 묶음."""
import zipfile
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "out" / "kmong"
ZIP = OUT / "크몽_이미지_묶음.zip"


def main():
    items = [(OUT / "메인이미지_652x488.png", "1_메인이미지", "메인 이미지 칸"),
             (OUT / "메인이미지_652x488@2x.png", "1_메인이미지", "메인 이미지 예비(선명한 판)")]
    for f in sorted((OUT / "상세페이지").glob("상세_??.png")): items.append((f, "2_상세이미지", "상세 이미지 칸, 번호 순서대로"))
    for f in sorted((OUT / "미리보기").glob("*.png")): items.append((f, "3_미리보기", "미리보기 이미지 칸, 번호 순서대로"))
    for f in sorted((OUT / "상세페이지").glob("상세_??_652px.jpg")): items.append((f, "예비_상세이미지_652px", "상세 이미지가 폭·용량 제한에 걸릴 때만"))
    lines = ["크몽 업로드용 이미지 목록", "아래 크기와 다르면 전송 중에 압축된 것이니 올리지 말고 다시 받습니다.", "",
             f"{'폴더/파일':<52}{'가로×세로(px)':<18}{'용량':<10}쓰는 곳"]
    with zipfile.ZipFile(ZIP, "w", zipfile.ZIP_DEFLATED) as z:
        for f, folder, use in items:
            w, h = Image.open(f).size
            arc = f"{folder}/{f.name}"
            z.write(f, arc)
            lines.append(f"{arc:<52}{f'{w}×{h}':<18}{f'{f.stat().st_size / 1024:.0f}KB':<10}{use}")
        z.writestr("파일목록.txt", "\ufeff" + "\r\n".join(lines) + "\r\n")
    print(f"{ZIP.name}: 이미지 {len(items)}개, {ZIP.stat().st_size / 1e6:.1f}MB")
    print("\n".join(lines[3:]))


if __name__ == "__main__":
    main()
