# Commands
PDFLATEX = pdflatex
PDFLATEXFLAGS = -interaction=nonstopmode \
	-halt-on-error -file-line-error
BIBTEX = bibtex
PYTHON ?= python3
PLASTEX ?= $(PYTHON) scripts/plastex_gerby.py
PLASTEXFLAGS ?=
PLASTEX_LOG ?= gerby/plastex.log
GERBY_UPDATE_FLAGS ?=
GERBY_ORDER ?= order-chapters.txt
GERBY_FILES ?= real-analysis.tex complex-analysis.tex functional-analysis.tex pde.tex probability.tex linear-algebra.tex combinatorics.tex groups.tex categories.tex homological-algebra.tex infty-categories.tex commutative-algebra.tex lie-algebras.tex representation-theory.tex vertex-algebras.tex springer.tex seminars-analysis-pde.tex smooth-manifolds.tex differential-topology.tex algebraic-topology.tex differential-geometry.tex symplectic-geometry.tex seminars-differential-geometry.tex xxii-egd-2026.tex complex-geometry.tex hodge-theory.tex variations-of-hodge-structures.tex k3.tex mumford-tate-groups-in-hodge-theory.tex seminars-complex-geometry.tex reading-the-masters.tex ringed-spaces.tex schemes.tex algebraic-geometry.tex stanley-reisner.tex surfaces.tex cremona-transformations.tex birational-maps-commutative-algebra.tex hodge-birational-atoms-2026.tex vbac.tex seminars-algebraic-geometry.tex 16th-alga-meeting-2026.tex iv-jornadas-lefschetz-2026.tex deformations.tex torelli.tex derived-categories-of-sheaves.tex homological-mirror-symmetry.tex geometric-invariant-theory.tex moduli-spaces-of-sheaves.tex bridgeland-stability-general-theory.tex geometric-stability-conditions-and-group-actions.tex hilbert-schemes.tex noncommutative-abelian-surfaces-and-kummer-type-hyperkahler-varieties.tex ai.tex computing-systems.tex classical-mechanics.tex electromagnetism.tex waves-and-optics.tex waves-in-fluids-iv.tex thermal-physics.tex quantum-mechanics.tex special-relativity.tex electric-forces-to-data.tex economy.tex governments-science-funding.tex linguistics.tex arte-moderna-brasileira.tex history.tex historia-do-brasil.tex seiberg-witten.tex history-philosophy-biology.tex chemistry.tex molecular-cell-biology.tex microbiology.tex protistology.tex mycology.tex botany.tex zoology.tex animal-histology.tex animal-physiology.tex systematics-biogeography.tex ecology-natural-resources.tex earth-sciences.tex biostatistics.tex mathematical-systems-biology.tex cimpa-el-salvador-2024.tex anthropology.tex religion.tex yang-mills-theory.tex seminars-algebra.tex seminars-physics.tex seminars-computing.tex oktobermat-2026.tex saet-2026.tex seminars-symplectic-geometry.tex seminars-dynamics.tex oktobermat-2024.tex quantum-groups.tex legal-2027.tex derived-categories.tex knot-theory.tex psychoanalysis.tex topological-groups.tex birman-hilden.tex yoga.tex plane-tessellations.tex polytopes.tex skeletal-polytopes.tex hyperkahler-fourfolds.tex ii-workshop-cbg-2027.tex geography.tex ancient-greece.tex music.tex architecture.tex technology-environment.tex historia-de-mexico.tex
GERBY_FILES += philosophy.tex
GERBY_PORT ?= 5001
PDFS = $(patsubst %.tex,%.pdf,$(GERBY_FILES)) book.pdf

# Default target: build all PDFs
.PHONY: all
all: $(PDFS)

# Rule to build a PDF from a .tex + .bib
%.pdf: %.tex %.aux preamble.tex my.bib
	$(PDFLATEX) $(PDFLATEXFLAGS) $*
	-$(BIBTEX) $*
	$(PDFLATEX) $(PDFLATEXFLAGS) $*
	$(PDFLATEX) $(PDFLATEXFLAGS) $*

# Generate .aux (used by bibtex)
%.aux: %.tex
	$(PDFLATEX) $(PDFLATEXFLAGS) $*

# Cross-chapter references in the integrated course projects.
# A standalone PDF can read a chapter's labels after its first pass.
classical-mechanics.pdf: pde.aux quantum-mechanics.aux symplectic-geometry.aux
quantum-mechanics.pdf: classical-mechanics.aux functional-analysis.aux symplectic-geometry.aux
symplectic-geometry.pdf: quantum-mechanics.aux complex-geometry.aux hodge-theory.aux
hilbert-schemes.pdf: vertex-algebras.aux algebraic-topology.aux
algebraic-topology.pdf vertex-algebras.pdf: hilbert-schemes.aux
springer.pdf: algebraic-topology.aux
variations-of-hodge-structures.pdf seminars-algebraic-geometry.pdf: quantum-mechanics.aux symplectic-geometry.aux
homological-mirror-symmetry.pdf: symplectic-geometry.aux

# Clean up all intermediate files
.PHONY: clean
clean:
	rm -f *.aux *.log *.out *.toc *.bbl *.blg *.pdf *.fdb_latexmk *.fls tmp/book.tex

tmp/book.tex: scripts/make_book.py preamble.tex order-chapters.txt $(GERBY_FILES)
	mkdir -p tmp
	$(PYTHON) scripts/make_book.py --order $(GERBY_ORDER) $(GERBY_FILES) > tmp/book.tex

.PHONY: book
book: book.pdf

book.pdf: tmp/book.tex my.bib
	$(PDFLATEX) $(PDFLATEXFLAGS) tmp/book
	$(BIBTEX) book
	$(PDFLATEX) $(PDFLATEXFLAGS) tmp/book
	$(PDFLATEX) $(PDFLATEXFLAGS) tmp/book

.PHONY: gerby-book gerby-tags gerby-render gerby-import gerby-downloads gerby-slides gerby-deploy-build gerby-serve gerby-serve-prod gerby-smoke

.PHONY: gerby-registry-check gerby-register gerby-book-source gerby-explain

gerby-registry-check:
	$(PYTHON) scripts/gerby_tagger.py --check

# The only target that allocates new tags.
# It also restores interrupted allocations.
gerby-register: gerby-book-source
	$(PYTHON) scripts/gerby_tagger.py \
		--allocate

gerby-explain:
	$(PYTHON) scripts/gerby_tagger.py \
		--explain $(TAG)

gerby-book: gerby-registry-check gerby-book-source

gerby-book-source:
	mkdir -p gerby
	$(PYTHON) scripts/make_gerby_book.py --order $(GERBY_ORDER) $(GERBY_FILES) > gerby/book.tex

gerby-tags: gerby-book
	$(PYTHON) scripts/gerby_tagger.py \
		--output gerby/tags

# Number subsubsections so that their tags
# get references (plasTeX defaults to 2).
gerby-render: gerby-tags
	rm -rf gerby/document
	printf 'y\n' | $(PLASTEX) $(PLASTEXFLAGS) --sec-num-depth=3 --renderer=Gerby --tags=gerby/tags --dir=gerby/document gerby/book.tex > $(PLASTEX_LOG) 2>&1 || (tail -n 120 $(PLASTEX_LOG); false)

gerby-import: gerby-render
	cd gerby-website/gerby/tools && PYTHONPATH=../.. $(PYTHON) update.py $(GERBY_UPDATE_FLAGS)

gerby-downloads: gerby-registry-check $(PDFS)
	mkdir -p gerby/downloads
	cp book.pdf gerby/downloads/book.pdf
	cp $(patsubst %.tex,%.pdf,$(GERBY_FILES)) gerby/downloads/
	cp religion.pdf gerby/downloads/candomble.pdf

# Beamer decks listed in slides/index.json.
# They are not chapters; see slides/README.md.
gerby-slides:
	$(PYTHON) scripts/build_slides.py

# A deck that fails to build must not stop
# the deployment of the book.
gerby-deploy-build: gerby-import gerby-downloads
	-$(MAKE) gerby-slides

gerby-serve:
	cd gerby-website && PYTHONPATH=. FLASK_APP=gerby $(PYTHON) -m flask run --host 127.0.0.1 --port $(GERBY_PORT)

gerby-serve-prod:
	cd gerby-website && PYTHONPATH=. gunicorn wsgi:application --bind 0.0.0.0:$(GERBY_PORT)

gerby-smoke:
	curl -fsS http://127.0.0.1:$(GERBY_PORT)/tag/0000 >/dev/null
	curl -fsS http://127.0.0.1:$(GERBY_PORT)/browse >/dev/null


.PHONY: clean-aux

clean-aux:
	find . -type f \( \
		-name '*.aux' -o \
		-name '*.log' -o \
		-name '*.out' -o \
		-name '*.toc' -o \
		-name '*.bbl' -o \
		-name '*.blg' -o \
		-name '*.fls' -o \
		-name '*.fdb_latexmk' -o \
		-name '*.synctex.gz' \
	\) -delete
