# Run all four tissues or specify names, e.g. Rscript process_tissue_pagoda.R ovary haltere
suppressPackageStartupMessages(library(hdf5r))
suppressPackageStartupMessages(library(Matrix))
suppressPackageStartupMessages(library(pagoda2))

input_dir <- path.expand("~/Downloads/SingleCell")
output_dir <- "outputs/PAGODA_correction_after_artefact_removal"
tissues <- commandArgs(trailingOnly = TRUE)
if (!length(tissues)) tissues <- c("ovary", "body", "haltere", "head")
dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)
dir.create("work", showWarnings = FALSE)

# Set other_annotation to "annotation" for the earlier body, haltere and head analysis.
other_annotation <- "R_annotation"
process_tissue <- function(tissue) {
  f <- H5File$new(file.path(input_dir, paste0("s_fca_biohub_", tissue, "_10x.loom")), mode = "r")
  on.exit(if (f$is_valid) f$close_all(), add = TRUE)
  cell_names <- f[["col_attrs/CellID"]][]
  gene_names <- f[["row_attrs/Gene"]][]
  field <- if (tissue == "ovary") "R_annotation" else other_annotation
  annotations <- setNames(f[[paste0("col_attrs/", field)]][], cell_names)
  a <- f[["matrix"]]
  parts <- lapply(seq.int(1L, length(gene_names), 256L), function(s) Matrix(a[, s:min(s + 255L, length(gene_names)), drop = FALSE], sparse = TRUE))
  bb <- do.call(cbind, parts)
  rm(parts)
  rownames(bb) <- cell_names
  colnames(bb) <- gene_names
  cc <- t(bb)
  rm(bb)
  f$close_all()
  gc()

  # Apply the initial cell filter and Pagoda2 before removing artefacts.
  pdf(if (tissue == "ovary") "work/pagoda_full_cell_filter_diagnostics.pdf" else paste0("work/", tissue, "_pagoda_cell_filter.pdf"))
  counts <- tryCatch(gene.vs.molecule.cell.filter(cc, min.cell.size = 500), finally = dev.off())
  rm(cc)
  gc()
  rownames(counts) <- make.unique(rownames(counts))
  r <- Pagoda2$new(counts, log.scale = TRUE, n.cores = 1)
  stopifnot(all(rownames(r$counts) %in% names(annotations)))
  keep <- annotations[rownames(r$counts)] != "artefact"
  stopifnot(!anyNA(keep))
  x <- r$counts[keep, , drop = FALSE]
  stopifnot(!any(annotations[rownames(x)] == "artefact"))

  # Compute gene statistics in blocks to limit memory usage.
  m <- v <- numeric(ncol(x))
  for (s in seq.int(1L, ncol(x), 128L)) {
    ix <- s:min(s + 127L, ncol(x))
    block <- as.matrix(x[, ix, drop = FALSE])
    m[ix] <- apply(block, 2, mean)
    v[ix] <- apply(block, 2, var)
  }
  d <- data.frame(gene = colnames(x), mean = m, var = v)
  d <- d[d$mean != 0, , drop = FALSE]
  d$fano <- d$var / d$mean
  stopifnot(all(is.finite(as.matrix(d[, -1]))))
  path <- file.path(output_dir, paste0(tissue, ".txt"))
  write.table(d, path, sep = "\t", quote = FALSE, row.names = FALSE)
  z <- read.delim(path, check.names = FALSE)
  stopifnot(identical(names(z), c("gene", "mean", "var", "fano")), nrow(z) == nrow(d), all(is.finite(as.matrix(z[, -1]))), all(z$mean != 0))

  if (tissue == "ovary") {
    saveRDS(x, "outputs/ovary_pagoda_then_remove_artefact_counts.rds")
    write.table(d, "outputs/ovary_pagoda_then_remove_artefact.txt", sep = "\t", quote = FALSE, row.names = FALSE)
    cells <- data.frame(CellID = rownames(x), R_annotation = unname(annotations[rownames(x)]))
    write.table(cells, "outputs/ovary_pagoda_then_remove_artefact_cells.tsv", sep = "\t", quote = FALSE, row.names = FALSE)
  }
  summary <- data.frame(tissue = tissue, original_cells = length(cell_names), cells_after_initial_filter = ncol(counts), cells_after_pagoda = nrow(r$counts),
                        artefact_cells_removed = sum(!keep), retained_cells = nrow(x), output_genes = nrow(d))
  write.table(summary, paste0("work/", tissue, "_pagoda_summary.tsv"), sep = "\t", quote = FALSE, row.names = FALSE)
  print(summary)
}

for (tissue in tissues) {
  process_tissue(tissue)
  gc()
}
