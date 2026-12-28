import sys
import xml.etree.ElementTree as ET
import zipfile


def main():
    with zipfile.ZipFile(sys.argv[1]) as z:
        tree = ET.fromstring(z.read("word/document.xml"))

    paragraphs = []
    for paragraph in tree.iter():
        if paragraph.tag.endswith("}p"):
            texts = [
                node.text
                for node in paragraph.iter()
                if node.tag.endswith("}t") and node.text
            ]
            if texts:
                paragraphs.append("".join(texts))

    with open("LICENSE", "w", encoding="utf-8") as f:
        f.write("\n\n".join(paragraphs) + "\n")


if __name__ == "__main__":
    main()
