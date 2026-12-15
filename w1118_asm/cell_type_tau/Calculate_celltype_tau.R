# Run once to generate gene_celltype_tau.csv for Figure S11.
library(hdf5r)
library(Matrix)
library(pagoda2)

output_dir <- path.expand("~/Downloads/ms_figure/github_code")
loom_dir <- path.expand("~/Downloads/SingleCell")
pagoda_dir <- path.expand("~/Downloads/PAGODA_correction_remove")
tissues <- c("antenna", "haltere", "leg", "proboscis_maxillarypalps", "wing", "body", "body_wall", "head", "heart", "gut", "ovary", "testis", "male_reproductiveglands")

normalize_gene <- function(x) tolower(trimws(x))

# Calculate Tau across observed cell types, excluding missing measurements.
calc_tau <- function(a) {
  n <- rowSums(is.finite(a))
  a[!is.finite(a)] <- 0
  maximum <- apply(a, 1, max)
  ifelse(n > 1 & maximum > 0, (n - rowSums(a) / maximum) / (n - 1), NA_real_)
}

# Calculate mean Pagoda2 expression by cell type from each original loom file.
celltype_means <- function(filename) {
  name <- tools::file_path_sans_ext(basename(filename))
  message("Processing ", name)
  f <- H5File$new(file.path(loom_dir, paste0("s_fca_biohub_", name, "_10x.loom")), mode = "r")
  on.exit(if (f$is_valid) f$close_all(), add = TRUE)
  cells <- f[["col_attrs/CellID"]][]
  gene_names <- f[["row_attrs/Gene"]][]
  field <- if (name == "testis") "S_annotation" else "R_annotation"
  ct <- setNames(f[[paste0("col_attrs/", field)]][], cells)
  a <- f[["matrix"]]
  parts <- lapply(seq.int(1L, length(gene_names), 256L), function(s) Matrix(a[, s:min(s + 255L, length(gene_names)), drop = FALSE], sparse = TRUE))
  x <- do.call(cbind, parts)
  rm(parts)
  f$close_all()
  dimnames(x) <- list(cells, gene_names)
  counts <- gene.vs.molecule.cell.filter(t(x), min.cell.size = 500, plot = FALSE)
  rm(x)
  gc()
  rownames(counts) <- make.unique(rownames(counts))
  r <- Pagoda2$new(counts, log.scale = TRUE, n.cores = 1)

  # Retain all annotated cell types except artefacts, including rare cell types.
  ct <- ct[rownames(r$counts)]
  keep <- !is.na(ct) & nzchar(ct) & normalize_gene(ct) != "artefact"
  ref <- read.delim(filename)
  x <- r$counts[keep, colnames(r$counts) %in% ref$gene, drop = FALSE]
  ct <- factor(ct[keep])
  n <- as.integer(table(ct))
  membership <- sparseMatrix(i = seq_len(nrow(x)), j = as.integer(ct), x = 1, dims = c(nrow(x), length(n)))
  means <- t(as.matrix(crossprod(membership, x)) / n)
  colnames(means) <- paste0(tolower(name), "__", levels(ct))
  stopifnot(setequal(rownames(means), ref$gene), max(abs(drop(means %*% n) / sum(n) - ref$mean[match(rownames(means), ref$gene)])) < 1e-8)
  means
}

files <- list.files(pagoda_dir, pattern = "[.]txt$", full.names = TRUE)
keys <- tolower(tools::file_path_sans_ext(basename(files)))
stopifnot(!anyDuplicated(keys), all(tissues %in% keys))
files <- files[keys %in% tissues]
means_list <- lapply(files, celltype_means)

# Preserve missing measurements as NA and observed zeros as zero.
ids <- sort(unique(unlist(lapply(means_list, rownames))))
mat <- do.call(cbind, lapply(means_list, function(x) x[match(ids, rownames(x)), , drop = FALSE]))
rownames(mat) <- ids
expr <- data.frame(gene = ids, mat, n_celltypes = rowSums(is.finite(mat)), max_mean = apply(mat, 1, max, na.rm = TRUE), tau = calc_tau(mat), check.names = FALSE)
# Match the original CSV by exporting the gene symbol "nan" as a blank field.
write.csv(transform(expr, gene = replace(gene, gene == "nan", NA_character_)), file.path(output_dir, "gene_celltype_tau.csv"), row.names = FALSE, na = "")
