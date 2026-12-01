import Foundation
import Testing
import UIKit

/// docs/specs/markdown/spec.md, math, through the reader.
@MainActor
@Suite(.serialized)
struct MathTests {
    @Test("[MARKDOWN-17.1] typesets inline and display formulas with the app's math fonts, as typed")
    func typesetsFormulas() async throws {
        let markdown = #"""
            Inline $a*b*c$ and $\{x\}$ here.

            $$\sum_{i=1}^n i$$
            """#
        let shown = try await ShownDocument.show(markdown, named: "Math.md")
        defer { shown.close() }
        let page = try await shown.formulas()
        #expect(page.map(\.source) == [#"a*b*c"#, #"\{x\}"#, #"\sum_{i=1}^n i"#], "each formula as typed")
        #expect(page.map(\.display) == [false, false, true], "inline, inline, display")
        let emphasis = try await shown.evaluate("return document.querySelectorAll('p > em, p > strong').length")
        #expect(emphasis as? Int == 0, "the * did not become emphasis")
        let fonts = try await shown.json(
            [Bool].self,
            """
            await document.fonts.ready;
            return ["KaTeX_Main", "KaTeX_Math"].map(family => [...document.fonts].some(face =>
              face.family.replace(/["']/g, "") === family && face.status === "loaded"));
            """)
        #expect(fonts == [true, true], "the app's math fonts are loaded")
    }

    @Test("[MARKDOWN-17.1] shows $$…$$ inside a sentence as display math on its own line")
    func showsDisplayMathInASentence() async throws {
        let shown = try await ShownDocument.show(#"The area is $$\pi r^2$$ for a circle."#, named: "Inline display.md")
        defer { shown.close() }
        let page = try await shown.formulas()
        #expect(page.map(\.source) == [#"\pi r^2"#])
        #expect(page.map(\.display) == [true], "display math")
        let lines = try await shown.json(
            [Double].self,
            """
            const formula = document.querySelector("annotation")?.closest(".katex-display") ?? null;
            const range = document.createRange();
            const words = [...document.querySelectorAll("p")].find(p => p.textContent.includes("The area is"));
            if (!formula || !words) return [];
            range.setStart(words.firstChild, 0);
            range.setEnd(words.firstChild, "The area is".length);
            return [range.getBoundingClientRect().bottom, formula.getBoundingClientRect().top];
            """)
        #expect(lines.count == 2 && lines[1] >= lines[0], "the formula starts below the words before it: \(lines)")
    }

    @Test("[MARKDOWN-18.1] shows an invalid formula's source in red and typesets the rest")
    func marksInvalidFormulas() async throws {
        let shown = try await ShownDocument.show(#"Bad $\frac{a$, good $x^2$, after."#, named: "Invalid.md")
        defer { shown.close() }
        struct Page: Decodable {
            let error: String?
            let red: Bool
            let after: Bool
        }
        let page = try await shown.json(
            Page.self,
            #"""
            const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
            let error = null, red = false;
            for (let node = walker.nextNode(); node; node = walker.nextNode()) {
              if (!node.data.includes("\\frac{a")) continue;
              error = node.data.trim();
              const [r, g, b] = getComputedStyle(node.parentElement).color.match(/[\d.]+/g).map(Number);
              red = r > 150 && g < 100 && b < 100;
              break;
            }
            return { error, red, after: document.body.innerText.includes("after.") };
            """#)
        #expect(page.error?.contains(#"\frac{a"#) == true, "the invalid formula's source stands where it was")
        #expect(page.red, "in red")
        #expect(page.after, "the rest of the page follows")
        #expect(try await shown.formulas().map(\.source) == ["x^2"], "the valid formula is typeset")
    }

    @Test("[MARKDOWN-19.1] shows prices, spaced dollars, escaped dollars, and code as text")
    func keepsDollarsAsText() async throws {
        let markdown = #"""
            It costs $5 and $10.

            Spaced: $ x$ and $x $.

            Escaped: \$x\$.

            Code: `$y$`.

            Parentheses: \(z\).

            Real: $x^2$.
            """#
        let shown = try await ShownDocument.show(markdown, named: "Dollars.md")
        defer { shown.close() }
        #expect(try await shown.formulas().map(\.source) == ["x^2"], "only the real formula is typeset")
        let text = try await shown.visibleText()
        for expected in [
            "It costs $5 and $10.", "Spaced: $ x$ and $x $.", "Escaped: $x$.", "Code: $y$.", "Parentheses: (z).",
        ] {
            #expect(text.contains(expected), "shows \(expected)")
        }
        let code = try await shown.evaluate("return document.querySelector('p code')?.textContent ?? null")
        #expect(code as? String == "$y$", "the dollars in code stay code")
    }

    @Test("[MARKDOWN-20.1] scrolls a wide display formula inside itself, never the page")
    func scrollsWideFormulas() async throws {
        let sum = (1...60).map { "x_{\($0)}" }.joined(separator: " + ")
        let shown = try await ShownDocument.show("Before.\n\n$$\(sum)$$\n\nAfter.", named: "Wide math.md")
        defer { shown.close() }
        #expect(try await shown.formulas().count == 1, "the formula is typeset")
        let page = try await shown.json(
            [Bool].self,
            """
            const formula = document.querySelector("annotation")?.closest(".katex-display") ?? null;
            let scrolls = false;
            for (let e = formula; e && e !== document.body; e = e.parentElement) {
              const overflow = getComputedStyle(e).overflowX;
              if ((overflow === "auto" || overflow === "scroll") && e.scrollWidth > e.clientWidth
                  && e.getBoundingClientRect().right <= innerWidth) { scrolls = true; break; }
            }
            return [scrolls, document.documentElement.scrollWidth <= innerWidth];
            """)
        #expect(page == [true, true], "the formula scrolls inside itself, the page does not: \(page)")
    }

    @Test("[MARKDOWN-24.1] keeps a scrolling inline formula on the line's baseline, at load and after the page turns")
    func keepsAScrollingFormulaOnTheBaseline() async throws {
        // About 60 letters with a subscript: too wide for a phone's column, with depth below its baseline.
        let name = String(repeating: "abcdefghij", count: 6)
        let shown = try await ShownDocument.show("Name: $\\mathrm{\(name)}_i$ ends.\n", named: "Scrolling.md")
        defer { shown.close() }
        let wide = CGSize(width: 1194, height: 834)
        for (size, label) in [
            (ShownDocument.phone, "at load"), (wide, "widened"), (ShownDocument.phone, "narrowed again"),
        ] {
            shown.window.frame = CGRect(origin: .zero, size: size)
            let scrolls = size.width < wide.width
            var line = try await shown.scrollingLine(containing: name)
            for _ in 0..<20 where line.scrolls != scrolls || abs(line.offset) > 1 {
                try await shown.settle(0.25)
                line = try await shown.scrollingLine(containing: name)
            }
            #expect(line.scrolls == scrolls, "\(label): the formula scrolls only while too wide: \(line)")
            #expect(line.onItsLine, "\(label): the box after the formula is on the formula's line: \(line)")
            #expect(abs(line.offset) <= 1, "\(label): its baseline sits on its line's, within a point: \(line)")
        }
    }

    @Test("[MARKDOWN-23.1] scrolls a wide inline formula inside itself, not the page; one that fits stays on the line")
    func scrollsWideInlineFormulas() async throws {
        let name = String(repeating: "abcdefghij", count: 30)
        let markdown = "Before.\n\nName: $\\mathrm{\(name)}$ ends.\n\nArea $y_i$ here\n"
        let shown = try await ShownDocument.show(markdown, named: "Wide inline.md")
        defer { shown.close() }
        #expect(try await shown.formulas().map(\.display) == [false, false], "both formulas are typeset inline")
        let page = try await shown.json(
            [Bool].self,
            """
            const annotation = [...document.querySelectorAll("annotation")].find(a => a.textContent.includes(name));
            const formula = annotation?.closest(".katex") ?? null;
            const paragraph = formula?.closest("p") ?? null;
            const words = paragraph ? [...paragraph.childNodes].find(n => n.nodeType === 3 && n.data.includes("Name:")) : null;
            let scrolls = false;
            for (let e = formula; e && e !== paragraph; e = e.parentElement) {
              const overflow = getComputedStyle(e).overflowX;
              if ((overflow === "auto" || overflow === "scroll") && e.scrollWidth > e.clientWidth
                  && e.getBoundingClientRect().right <= innerWidth && !e.contains(words)) { scrolls = true; break; }
            }
            return [!!words, scrolls, document.documentElement.scrollWidth <= innerWidth];
            """, ["name": name])
        #expect(page == [true, true, true], "the formula scrolls inside itself, the page does not: \(page)")

        // Zero-size boxes sit on the baseline: one before `Area`, one inside the formula's own line.
        // A formula raised or lowered as a whole, as an inline-block that scrolls would be, moves the second.
        let offset = try await shown.json(
            [Double].self,
            """
            const annotation = [...document.querySelectorAll("annotation")].find(a => a.textContent.trim() === "y_i");
            // KaTeX's first box in its rendering holds the formula's line, with the formula's baseline.
            const base = annotation?.closest(".katex")?.querySelector(".katex-html > span");
            if (!base) return [];
            const marker = () => {
              const box = document.createElement("span");
              box.style.cssText = "display: inline-block; width: 0; height: 0; padding: 0; border: 0";
              return box;
            };
            const outside = marker(), inside = marker();
            base.closest("p").prepend(outside);
            base.prepend(inside);
            const offset = inside.getBoundingClientRect().top - outside.getBoundingClientRect().top;
            outside.remove();
            inside.remove();
            return [offset];
            """)
        let shift = try #require(offset.first, "y_i is typeset")
        #expect(abs(shift) <= 1, "y_i sits on the line's baseline, \(shift) pt off")
    }

    @Test("[MARKDOWN-23.1] checks again when the page narrows and widens, so a formula scrolls only while too wide")
    func checksAgainWhenThePageChangesWidth() async throws {
        // About 60 letters: wider than a phone's column, narrower than an iPad's. The subscript gives
        // the formula depth below its baseline, so a box that lifts it shows.
        let name = String(repeating: "abcdefghij", count: 6)
        let markdown = "Name: $\\mathrm{\(name)}_i$ ends.\n"
        let wide = CGSize(width: 1194, height: 834)
        let shown = try await ShownDocument.show(markdown, named: "Turning.md", in: wide)
        defer { shown.close() }
        let atFirst = try await shown.inlineFormula(containing: name)
        #expect(!atFirst.scrolls && abs(atFirst.offset) <= 1, "on a wide page it fits, on the line: \(atFirst)")

        for (size, label) in [
            (ShownDocument.phone, "narrowed"), (wide, "widened again"), (ShownDocument.phone, "narrowed again"),
        ] {
            shown.window.frame = CGRect(origin: .zero, size: size)
            var formula = try await shown.inlineFormula(containing: name)
            let tooWide = size.width < wide.width
            // MARKDOWN-23.1 keeps a formula that fits on the baseline; one that scrolls may sit lower.
            for _ in 0..<20
            where formula.scrolls != tooWide || !formula.pageFits || (!tooWide && abs(formula.offset) > 1) {
                try await shown.settle(0.25)
                formula = try await shown.inlineFormula(containing: name)
            }
            #expect(formula.pageFits, "\(label): the page does not scroll sideways: \(formula)")
            #expect(formula.scrolls == tooWide, "\(label): the formula scrolls only while too wide: \(formula)")
            if !tooWide {
                #expect(
                    abs(formula.offset) <= 1,
                    "\(label): the formula, which fits, sits on the line's baseline: \(formula)")
            }
        }
    }
}

extension ShownDocument {
    /// For the inline formula whose TeX contains `tex`: whether a box between it and its paragraph
    /// scrolls sideways, how far its line's baseline sits from the paragraph's, and whether the page
    /// itself fits the window.
    fileprivate func inlineFormula(containing tex: String) async throws -> (
        scrolls: Bool, offset: Double, pageFits: Bool
    ) {
        let found = try await json(
            [Double].self,
            """
            const annotation = [...document.querySelectorAll("annotation")].find(a => a.textContent.includes(tex));
            const formula = annotation?.closest(".katex");
            const paragraph = formula?.closest("p");
            const line = formula?.querySelector(".katex-html > span");
            if (!formula || !paragraph || !line) return [];
            let scrolls = 0;
            for (let e = formula; e && e !== paragraph; e = e.parentElement) {
              const overflow = getComputedStyle(e).overflowX;
              if ((overflow === "auto" || overflow === "scroll") && e.scrollWidth > e.clientWidth + 1) scrolls = 1;
            }
            const marker = () => {
              const box = document.createElement("span");
              box.style.cssText = "display: inline-block; width: 0; height: 0; padding: 0; border: 0";
              return box;
            };
            const outside = marker(), inside = marker();
            paragraph.prepend(outside);
            line.prepend(inside);
            const offset = inside.getBoundingClientRect().top - outside.getBoundingClientRect().top;
            outside.remove();
            inside.remove();
            return [scrolls, offset, document.documentElement.scrollWidth <= innerWidth ? 1 : 0];
            """, ["tex": tex])
        try #require(found.count == 3, "the formula is typeset")
        return (found[0] == 1, found[1], found[2] == 1)
    }
}

extension ShownDocument {
    /// For the inline formula whose TeX contains `tex`: whether a box between it and its paragraph
    /// scrolls sideways, and how far the baseline of its letters sits from the baseline of the line
    /// it is on, each found by a zero-size box: one at the start of its letters, one right after it
    /// in the paragraph. A scrolling formula is as wide as the column, so it takes a line of its own.
    fileprivate func scrollingLine(containing tex: String) async throws -> (
        scrolls: Bool, offset: Double, onItsLine: Bool
    ) {
        let found = try await json(
            [Double].self,
            """
            const annotation = [...document.querySelectorAll("annotation")].find(a => a.textContent.includes(tex));
            const formula = annotation?.closest(".katex");
            const paragraph = formula?.closest("p");
            const line = formula?.querySelector(".katex-html > span");
            if (!formula || !paragraph || !line) return [];
            let scrolls = 0;
            for (let e = formula; e && e !== paragraph; e = e.parentElement) {
              const overflow = getComputedStyle(e).overflowX;
              if ((overflow === "auto" || overflow === "scroll") && e.scrollWidth > e.clientWidth + 1) scrolls = 1;
            }
            let outer = formula;
            while (outer.parentElement !== paragraph) outer = outer.parentElement;
            const marker = () => {
              const box = document.createElement("span");
              box.style.cssText = "display: inline-block; width: 0; height: 0; padding: 0; border: 0";
              return box;
            };
            const after = marker(), inside = marker();
            outer.after(after);
            line.prepend(inside);
            const offset = inside.getBoundingClientRect().top - after.getBoundingClientRect().top;
            const onItsLine = Math.abs(after.getBoundingClientRect().left - outer.getBoundingClientRect().right) <= 1;
            after.remove();
            inside.remove();
            return [scrolls, offset, onItsLine ? 1 : 0];
            """, ["tex": tex])
        try #require(found.count == 3, "the formula is typeset")
        return (found[0] == 1, found[1], found[2] == 1)
    }
}

/// One typeset formula: its TeX source as KaTeX recorded it, and whether it is display math.
private struct Formula: Decodable {
    let source: String
    let display: Bool
}

extension ShownDocument {
    /// The formulas KaTeX typeset on the page, in order.
    fileprivate func formulas() async throws -> [Formula] {
        try await json(
            [Formula].self,
            """
            return [...document.querySelectorAll('annotation[encoding="application/x-tex"]')].map(a => ({
              source: a.textContent, display: !!a.closest(".katex-display")
            }));
            """)
    }
}
