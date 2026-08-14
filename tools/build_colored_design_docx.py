from __future__ import annotations

import re
from pathlib import Path

from docx import Document
from docx.enum.section import WD_SECTION
from docx.enum.table import WD_CELL_VERTICAL_ALIGNMENT, WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Inches, Pt, RGBColor


ROOT = Path(r"E:\VB\game")
SOURCE = ROOT / "精卫·衔石羽设计文档.md"
OUTPUT = ROOT / "精卫·衔石羽设计文档（彩色修订版）.docx"

ROUTE_ONE = "C65D21"
ROUTE_THREE = "6657C7"
BODY = "202124"
MUTED = "62666B"
H1 = "2E74B5"
H3 = "1F4D78"
TABLE_FILL = "E8EEF5"
CALLOUT_FILL = "F4F6F9"
RULE = "D7DCE2"


def rgb(hex_color: str | None) -> RGBColor | None:
    if not hex_color:
        return None
    return RGBColor.from_string(hex_color.replace("#", "").upper())


def set_east_asia_font(run, east_asia: str = "Microsoft YaHei") -> None:
    run.font.name = "Calibri"
    rpr = run._element.get_or_add_rPr()
    rfonts = rpr.rFonts
    if rfonts is None:
        rfonts = OxmlElement("w:rFonts")
        rpr.insert(0, rfonts)
    rfonts.set(qn("w:ascii"), "Calibri")
    rfonts.set(qn("w:hAnsi"), "Calibri")
    rfonts.set(qn("w:eastAsia"), east_asia)


def style_run(run, *, size: float | None = None, bold: bool | None = None,
              italic: bool | None = None, color: str | None = None) -> None:
    set_east_asia_font(run)
    if size is not None:
        run.font.size = Pt(size)
    if bold is not None:
        run.bold = bold
    if italic is not None:
        run.italic = italic
    if color is not None:
        run.font.color.rgb = rgb(color)


def set_cell_margins(cell, top=80, start=120, bottom=80, end=120) -> None:
    tc = cell._tc
    tc_pr = tc.get_or_add_tcPr()
    tc_mar = tc_pr.first_child_found_in("w:tcMar")
    if tc_mar is None:
        tc_mar = OxmlElement("w:tcMar")
        tc_pr.append(tc_mar)
    for tag, value in (("top", top), ("start", start), ("bottom", bottom), ("end", end)):
        node = tc_mar.find(qn(f"w:{tag}"))
        if node is None:
            node = OxmlElement(f"w:{tag}")
            tc_mar.append(node)
        node.set(qn("w:w"), str(value))
        node.set(qn("w:type"), "dxa")


def set_cell_shading(cell, fill: str) -> None:
    tc_pr = cell._tc.get_or_add_tcPr()
    shd = tc_pr.find(qn("w:shd"))
    if shd is None:
        shd = OxmlElement("w:shd")
        tc_pr.append(shd)
    shd.set(qn("w:fill"), fill)


def set_repeat_table_header(row) -> None:
    tr_pr = row._tr.get_or_add_trPr()
    tbl_header = OxmlElement("w:tblHeader")
    tbl_header.set(qn("w:val"), "true")
    tr_pr.append(tbl_header)


def set_row_cant_split(row) -> None:
    tr_pr = row._tr.get_or_add_trPr()
    cant_split = OxmlElement("w:cantSplit")
    cant_split.set(qn("w:val"), "true")
    tr_pr.append(cant_split)


def create_numbering_id(doc: Document, start: int = 1) -> int:
    numbering = doc.part.numbering_part.element
    abstract_ids = [int(node.get(qn("w:abstractNumId"))) for node in numbering.findall(qn("w:abstractNum"))]
    num_ids = [int(node.get(qn("w:numId"))) for node in numbering.findall(qn("w:num"))]
    # Use a high range so custom restartable lists can never collide with the
    # built-in List Bullet/List Number definitions shipped in Word's template.
    abstract_id = max(abstract_ids + [999]) + 1
    num_id = max(num_ids + [999]) + 1

    abstract = OxmlElement("w:abstractNum")
    abstract.set(qn("w:abstractNumId"), str(abstract_id))
    multi = OxmlElement("w:multiLevelType")
    multi.set(qn("w:val"), "multilevel")
    abstract.append(multi)

    for level in range(3):
        lvl = OxmlElement("w:lvl")
        lvl.set(qn("w:ilvl"), str(level))

        start_node = OxmlElement("w:start")
        start_node.set(qn("w:val"), str(start if level == 0 else 1))
        lvl.append(start_node)

        num_fmt = OxmlElement("w:numFmt")
        num_fmt.set(qn("w:val"), "decimal")
        lvl.append(num_fmt)

        lvl_text = OxmlElement("w:lvlText")
        lvl_text.set(qn("w:val"), f"%{level + 1}.")
        lvl.append(lvl_text)

        suff = OxmlElement("w:suff")
        suff.set(qn("w:val"), "tab")
        lvl.append(suff)

        p_pr = OxmlElement("w:pPr")
        tabs = OxmlElement("w:tabs")
        tab = OxmlElement("w:tab")
        tab.set(qn("w:val"), "num")
        tab.set(qn("w:pos"), str(540 + level * 540))
        tabs.append(tab)
        p_pr.append(tabs)
        ind = OxmlElement("w:ind")
        ind.set(qn("w:left"), str(540 + level * 540))
        ind.set(qn("w:hanging"), "270")
        p_pr.append(ind)
        lvl.append(p_pr)

        r_pr = OxmlElement("w:rPr")
        r_fonts = OxmlElement("w:rFonts")
        r_fonts.set(qn("w:ascii"), "Calibri")
        r_fonts.set(qn("w:hAnsi"), "Calibri")
        r_fonts.set(qn("w:eastAsia"), "Microsoft YaHei")
        r_pr.append(r_fonts)
        lvl.append(r_pr)
        abstract.append(lvl)

    # OOXML requires every abstractNum to appear before the concrete num
    # instances. Appending an abstractNum after existing num nodes makes Word
    # repair the numbering part and can corrupt unrelated bullet styles.
    first_num_index = len(numbering)
    for child_index, child in enumerate(numbering):
        if child.tag == qn("w:num"):
            first_num_index = child_index
            break
    numbering.insert(first_num_index, abstract)
    num = OxmlElement("w:num")
    num.set(qn("w:numId"), str(num_id))
    abstract_ref = OxmlElement("w:abstractNumId")
    abstract_ref.set(qn("w:val"), str(abstract_id))
    num.append(abstract_ref)
    level_override = OxmlElement("w:lvlOverride")
    level_override.set(qn("w:ilvl"), "0")
    start_override = OxmlElement("w:startOverride")
    start_override.set(qn("w:val"), str(start))
    level_override.append(start_override)
    num.append(level_override)
    numbering.append(num)
    return num_id


def apply_numbering(paragraph, num_id: int, level: int = 0) -> None:
    p_pr = paragraph._p.get_or_add_pPr()
    num_pr = p_pr.find(qn("w:numPr"))
    if num_pr is None:
        num_pr = OxmlElement("w:numPr")
        p_pr.append(num_pr)
    ilvl = OxmlElement("w:ilvl")
    ilvl.set(qn("w:val"), str(level))
    num_id_node = OxmlElement("w:numId")
    num_id_node.set(qn("w:val"), str(num_id))
    num_pr.append(ilvl)
    num_pr.append(num_id_node)
    paragraph.paragraph_format.space_after = Pt(4)
    paragraph.paragraph_format.line_spacing = 1.25


def set_table_geometry(table, widths: list[int]) -> None:
    total = sum(widths)
    table.autofit = False
    table.alignment = WD_TABLE_ALIGNMENT.LEFT
    tbl_pr = table._tbl.tblPr

    tbl_w = tbl_pr.find(qn("w:tblW"))
    if tbl_w is None:
        tbl_w = OxmlElement("w:tblW")
        tbl_pr.append(tbl_w)
    tbl_w.set(qn("w:w"), str(total))
    tbl_w.set(qn("w:type"), "dxa")

    tbl_ind = tbl_pr.find(qn("w:tblInd"))
    if tbl_ind is None:
        tbl_ind = OxmlElement("w:tblInd")
        tbl_pr.append(tbl_ind)
    tbl_ind.set(qn("w:w"), "120")
    tbl_ind.set(qn("w:type"), "dxa")

    layout = tbl_pr.find(qn("w:tblLayout"))
    if layout is None:
        layout = OxmlElement("w:tblLayout")
        tbl_pr.append(layout)
    layout.set(qn("w:type"), "fixed")

    grid = table._tbl.tblGrid
    for child in list(grid):
        grid.remove(child)
    for width in widths:
        col = OxmlElement("w:gridCol")
        col.set(qn("w:w"), str(width))
        grid.append(col)

    for row in table.rows:
        set_row_cant_split(row)
        for idx, cell in enumerate(row.cells):
            tc_pr = cell._tc.get_or_add_tcPr()
            tc_w = tc_pr.find(qn("w:tcW"))
            if tc_w is None:
                tc_w = OxmlElement("w:tcW")
                tc_pr.append(tc_w)
            tc_w.set(qn("w:w"), str(widths[idx]))
            tc_w.set(qn("w:type"), "dxa")
            cell.width = Inches(widths[idx] / 1440)
            set_cell_margins(cell)


def choose_widths(rows: list[list[str]]) -> list[int]:
    cols = len(rows[0])
    if cols == 2:
        return [2700, 6660]
    if cols == 3:
        return [1800, 3780, 3780]
    if cols == 4:
        return [1900, 2460, 2460, 2540]
    if cols == 5:
        return [1500, 1200, 1200, 1400, 4060]
    base = 9360 // cols
    widths = [base] * cols
    widths[-1] += 9360 - sum(widths)
    return widths


def add_bottom_border(paragraph, color=RULE, size="6") -> None:
    p_pr = paragraph._p.get_or_add_pPr()
    p_bdr = p_pr.find(qn("w:pBdr"))
    if p_bdr is None:
        p_bdr = OxmlElement("w:pBdr")
        p_pr.append(p_bdr)
    bottom = OxmlElement("w:bottom")
    bottom.set(qn("w:val"), "single")
    bottom.set(qn("w:sz"), size)
    bottom.set(qn("w:space"), "1")
    bottom.set(qn("w:color"), color)
    p_bdr.append(bottom)


def add_callout_format(paragraph) -> None:
    p_pr = paragraph._p.get_or_add_pPr()
    shd = OxmlElement("w:shd")
    shd.set(qn("w:fill"), CALLOUT_FILL)
    p_pr.append(shd)
    p_bdr = OxmlElement("w:pBdr")
    left = OxmlElement("w:left")
    left.set(qn("w:val"), "single")
    left.set(qn("w:sz"), "18")
    left.set(qn("w:space"), "6")
    left.set(qn("w:color"), H1)
    p_bdr.append(left)
    p_pr.append(p_bdr)
    paragraph.paragraph_format.left_indent = Inches(0.12)
    paragraph.paragraph_format.right_indent = Inches(0.08)
    paragraph.paragraph_format.space_before = Pt(4)
    paragraph.paragraph_format.space_after = Pt(8)


def normalize_inline_text(text: str) -> str:
    text = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", text)
    text = text.replace("`", "")
    return text


def add_rich_text(paragraph, text: str, default_color: str | None = None,
                  default_bold: bool = False, size: float | None = None) -> None:
    text = normalize_inline_text(text.rstrip().rstrip("  "))
    tokens = re.split(r"(<[^>]+>|\*\*)", text)
    color_stack: list[str | None] = [default_color]
    bold_stack: list[bool] = [default_bold]
    italic = False

    for token in tokens:
        if not token:
            continue
        lower = token.lower()
        if lower.startswith("<span"):
            match = re.search(r"color\s*:\s*#?([0-9a-fA-F]{6})", token)
            color_stack.append(match.group(1).upper() if match else color_stack[-1])
            continue
        if lower == "</span>":
            if len(color_stack) > 1:
                color_stack.pop()
            continue
        if lower == "<strong>":
            bold_stack.append(True)
            continue
        if lower == "</strong>":
            if len(bold_stack) > 1:
                bold_stack.pop()
            continue
        if lower in ("<em>", "<i>"):
            italic = True
            continue
        if lower in ("</em>", "</i>"):
            italic = False
            continue
        if token == "**":
            if len(bold_stack) > 1:
                bold_stack.pop()
            else:
                bold_stack.append(not bold_stack[-1])
            continue
        if token.startswith("<") and token.endswith(">"):
            continue
        run = paragraph.add_run(token)
        style_run(run, size=size, bold=bold_stack[-1], italic=italic,
                  color=color_stack[-1] or BODY)


def setup_document() -> Document:
    doc = Document()
    section = doc.sections[0]
    section.page_width = Inches(8.5)
    section.page_height = Inches(11)
    section.top_margin = Inches(1)
    section.right_margin = Inches(1)
    section.bottom_margin = Inches(1)
    section.left_margin = Inches(1)
    section.header_distance = Inches(0.492)
    section.footer_distance = Inches(0.492)

    styles = doc.styles
    normal = styles["Normal"]
    normal.font.name = "Calibri"
    normal._element.rPr.rFonts.set(qn("w:eastAsia"), "Microsoft YaHei")
    normal.font.size = Pt(11)
    normal.font.color.rgb = rgb(BODY)
    normal.paragraph_format.space_before = Pt(0)
    normal.paragraph_format.space_after = Pt(6)
    normal.paragraph_format.line_spacing = 1.25

    heading_tokens = {
        "Heading 1": (16, H1, 18, 10),
        "Heading 2": (13, H1, 14, 7),
        "Heading 3": (12, H3, 10, 5),
    }
    for name, (font_size, color, before, after) in heading_tokens.items():
        style = styles[name]
        style.font.name = "Calibri"
        style._element.rPr.rFonts.set(qn("w:eastAsia"), "Microsoft YaHei")
        style.font.size = Pt(font_size)
        style.font.bold = True
        style.font.color.rgb = rgb(color)
        style.paragraph_format.space_before = Pt(before)
        style.paragraph_format.space_after = Pt(after)
        style.paragraph_format.keep_with_next = True

    for name in ("List Bullet", "List Number"):
        style = styles[name]
        style.font.name = "Calibri"
        style._element.rPr.rFonts.set(qn("w:eastAsia"), "Microsoft YaHei")
        style.font.size = Pt(11)
        style.paragraph_format.left_indent = Inches(0.375)
        style.paragraph_format.first_line_indent = Inches(-0.188)
        style.paragraph_format.space_after = Pt(4)
        style.paragraph_format.line_spacing = 1.25

    header = section.header
    header_p = header.paragraphs[0]
    header_p.alignment = WD_ALIGN_PARAGRAPH.LEFT
    header_p.paragraph_format.space_after = Pt(0)
    add_rich_text(header_p, "精卫·衔石羽设计文档｜0.5 彩色修订版", MUTED, size=9)

    footer = section.footer
    footer_p = footer.paragraphs[0]
    footer_p.alignment = WD_ALIGN_PARAGRAPH.RIGHT
    footer_p.paragraph_format.space_before = Pt(0)
    run = footer_p.add_run("第 ")
    style_run(run, size=9, color=MUTED)
    fld = OxmlElement("w:fldSimple")
    fld.set(qn("w:instr"), "PAGE")
    footer_p._p.append(fld)
    run = footer_p.add_run(" 页")
    style_run(run, size=9, color=MUTED)

    doc.core_properties.title = "精卫·衔石羽设计文档（彩色修订版）"
    doc.core_properties.subject = "保留 0.4 原始内容并以实际字体颜色标记 0.5 路线一与路线三更新"
    doc.core_properties.author = "游戏项目组"
    return doc


def parse_table(lines: list[str], start: int) -> tuple[list[list[str]], int]:
    raw_rows = []
    index = start
    while index < len(lines) and lines[index].strip().startswith("|"):
        cells = [cell.strip() for cell in lines[index].strip().strip("|").split("|")]
        raw_rows.append(cells)
        index += 1
    rows = []
    for row in raw_rows:
        if all(re.fullmatch(r":?-{3,}:?", cell) for cell in row):
            continue
        rows.append(row)
    return rows, index


def add_table(doc: Document, rows: list[list[str]]) -> None:
    if not rows:
        return
    cols = len(rows[0])
    table = doc.add_table(rows=len(rows), cols=cols)
    table.style = "Table Grid"
    widths = choose_widths(rows)
    set_table_geometry(table, widths)
    set_repeat_table_header(table.rows[0])

    for r_idx, row in enumerate(rows):
        for c_idx, value in enumerate(row):
            cell = table.cell(r_idx, c_idx)
            cell.vertical_alignment = WD_CELL_VERTICAL_ALIGNMENT.CENTER
            if r_idx == 0:
                set_cell_shading(cell, TABLE_FILL)
            paragraph = cell.paragraphs[0]
            paragraph.paragraph_format.space_before = Pt(0)
            paragraph.paragraph_format.space_after = Pt(0)
            paragraph.paragraph_format.line_spacing = 1.1
            if c_idx > 0 and len(value) <= 14:
                paragraph.alignment = WD_ALIGN_PARAGRAPH.CENTER
            add_rich_text(paragraph, value, BODY, default_bold=(r_idx == 0), size=9.5)
    after = doc.add_paragraph()
    after.paragraph_format.space_after = Pt(2)


def build() -> tuple[int, int, int]:
    lines = SOURCE.read_text(encoding="utf-8").splitlines()
    doc = setup_document()
    current_color: str | None = None
    active_num_id: int | None = None
    index = 0
    colored_one = 0
    colored_three = 0

    while index < len(lines):
        raw = lines[index]
        stripped = raw.strip()

        if not stripped:
            index += 1
            continue

        raw_number_match = re.match(r"^(\s*)(\d+)\.\s+(.*)$", raw)
        plain_line = re.sub(r"<[^>]+>", "", stripped).replace("**", "")
        html_number_match = None if raw_number_match else re.match(r"^(\d+)\.\s+(.*)$", plain_line)
        is_numbered_line = raw_number_match is not None or html_number_match is not None
        if not is_numbered_line:
            active_num_id = None

        div_open = re.fullmatch(r'<div style="color:#([0-9A-Fa-f]{6})">', stripped)
        if div_open:
            current_color = div_open.group(1).upper()
            index += 1
            continue
        if stripped == "</div>":
            current_color = None
            index += 1
            continue
        if stripped in ("<ul>", "</ul>"):
            index += 1
            continue

        if stripped.startswith("|"):
            rows, index = parse_table(lines, index)
            add_table(doc, rows)
            continue

        if stripped == "---":
            divider = doc.add_paragraph()
            divider.paragraph_format.space_before = Pt(4)
            divider.paragraph_format.space_after = Pt(6)
            add_bottom_border(divider)
            index += 1
            continue

        if stripped.startswith("# "):
            p = doc.add_paragraph()
            p.paragraph_format.space_before = Pt(0)
            p.paragraph_format.space_after = Pt(12)
            p.paragraph_format.keep_with_next = True
            add_rich_text(p, stripped[2:], H3, default_bold=True, size=24)
            index += 1
            continue

        heading_match = re.match(r"^(##|###|####)\s+(.*)$", stripped)
        if heading_match:
            level = {"##": 1, "###": 2, "####": 3}[heading_match.group(1)]
            p = doc.add_paragraph(style=f"Heading {level}")
            add_rich_text(p, heading_match.group(2), current_color)
            index += 1
            continue

        html_heading = re.fullmatch(r"<h3>(.*?)</h3>", stripped)
        if html_heading:
            p = doc.add_paragraph(style="Heading 2")
            add_rich_text(p, html_heading.group(1), current_color)
            index += 1
            continue

        html_para = re.fullmatch(r"<p>(.*?)</p>", stripped)
        if html_para:
            p = doc.add_paragraph()
            add_rich_text(p, html_para.group(1), current_color)
            index += 1
            continue

        html_li = re.fullmatch(r"<li>(.*?)</li>", stripped)
        if html_li:
            p = doc.add_paragraph(style="List Bullet")
            add_rich_text(p, html_li.group(1), current_color)
            index += 1
            continue

        if stripped.startswith(">"):
            p = doc.add_paragraph()
            add_callout_format(p)
            add_rich_text(p, stripped.lstrip("> "), current_color)
            index += 1
            continue

        bullet_match = re.match(r"^(\s*)[-*]\s+(.*)$", raw)
        if bullet_match:
            level = min(len(bullet_match.group(1)) // 2, 2)
            style_name = "List Bullet" if level == 0 else f"List Bullet {level + 1}"
            p = doc.add_paragraph(style=style_name)
            add_rich_text(p, bullet_match.group(2), current_color)
            index += 1
            continue

        if is_numbered_line:
            if raw_number_match:
                indent, start_text, content = raw_number_match.groups()
                level = min(len(indent) // 2, 2)
                line_color = current_color
            else:
                start_text, content = html_number_match.groups()
                level = 0
                color_match = re.search(r"color\s*:\s*#?([0-9a-fA-F]{6})", stripped)
                line_color = color_match.group(1).upper() if color_match else current_color
            if active_num_id is None:
                active_num_id = create_numbering_id(doc, int(start_text))
            p = doc.add_paragraph()
            apply_numbering(p, active_num_id, level)
            add_rich_text(p, content, line_color)
            index += 1
            continue

        p = doc.add_paragraph()
        add_rich_text(p, stripped, current_color)
        index += 1

    for paragraph in doc.paragraphs:
        for run in paragraph.runs:
            if run.font.color.rgb is None:
                continue
            color_value = str(run.font.color.rgb).upper()
            if color_value == ROUTE_ONE:
                colored_one += 1
            elif color_value == ROUTE_THREE:
                colored_three += 1

    if colored_one == 0 or colored_three == 0:
        raise RuntimeError("彩色修订未写入 DOCX。")

    doc.save(OUTPUT)
    return len(doc.paragraphs), colored_one, colored_three


if __name__ == "__main__":
    paragraphs, route_one_runs, route_three_runs = build()
    print(f"OUTPUT={OUTPUT}")
    print(f"PARAGRAPHS={paragraphs}")
    print(f"ROUTE_ONE_COLORED_RUNS={route_one_runs}")
    print(f"ROUTE_THREE_COLORED_RUNS={route_three_runs}")
