# Table S3. Fano factor across tissues
if (!l10n_info()[["UTF-8"]]) invisible(Sys.setlocale("LC_CTYPE", "en_US.UTF-8"))
library(dplyr)
library(stringr)

# Set TRUE to run the original cell-type analysis (Table S5) instead.
by_cell_type <- FALSE

sig_label <- function(p) {
  ifelse(p < 0.001, "***", ifelse(p < 0.01, "**", ifelse(p < 0.05, "*", "ns")))
}

filter_by_rnaseq_first <- function(data, name) {
  path <- file.path("~/Downloads/RNA-seq", paste0(name, ".txt"))
  if (!file.exists(path)) path <- file.path("~/Downloads/RNA-seq/ML", paste0(name, ".txt"))
  if (!file.exists(path)) stop("Missing RNA-seq file for ", name)
  RNA <- read.delim(path)
  symbols <- if ("current_symbol" %in% names(RNA)) RNA$current_symbol else RNA$x
  if (is.null(symbols)) stop("Missing gene symbols in ", path)
  data %>% mutate(lower = tolower(gene)) %>% filter(lower %in% tolower(symbols))
}

tissues <- c("antenna", "body_wall", "body", "gut", "haltere", "head", "heart", "leg", "male_ReproductiveGlands", "ovary", "proboscis_MaxillaryPalps", "testis", "wing")
filenames <- paste0("s_fca_biohub_", tissues, "_10x.loom")
tissue_labels <- str_replace_all(tissues, "_", " ") %>% str_replace("ReproductiveGlands", "Reproductive Glands") %>% str_replace("MaxillaryPalps", "Maxillary Palps")

results_base <- read.csv("~/Downloads/gene_TE_20kb_window_one2one.csv")
TE.1 <- read.csv("~/Downloads/TE_nearest_gene_exon_CDS_multi.txt", sep = "\t", header = FALSE)
TE_keys <- c("seqid", "te_start", "te_end", "te_family", "te_score", "te_strand")
colnames(TE.1) <- c(TE_keys, "annotation_gene", "annotation_distance", "boolean_all", "CDS_overlap", "multi")
results <- merge(results_base, TE.1[, c(TE_keys, "boolean_all", "CDS_overlap", "multi")], by = TE_keys)
results <- results %>% mutate(lower = tolower(gene)) %>% select(-gene)


# Keep full p-values for tissue comparisons and the original precision for cell types.
report_p <- function(p) if (by_cell_type) signif(p, 3) else p

# Compare the three gene groups using the same filters as Table S4.
run_one_group <- function(gene_df, name, ct_label, n_cells, results) {
  gene_df <- gene_df %>% filter(is.finite(mean), mean > 0, is.finite(fano))
  # RNA-seq filter
  gene_df <- filter_by_rnaseq_first(gene_df, name = name)

  # Exclude all genes in the 20 kb TE window from controls before filtering TE classes.
  control_df <- gene_df %>% filter(!lower %in% results$lower)
  TE.2 <- merge(results, gene_df, by = "lower")
  TE.3 <- TE.2 %>% filter(seqid != "DroRef.scaffold.5_RagTag", gene != "NA", !grepl("^RC/", te_family)) %>% mutate(distance = as.numeric(distance)) %>% filter(!is.na(distance))

  intronic_df <- TE.3 %>% filter(distance == 0 & boolean_all == TRUE)

  intergenic_df <- TE.3 %>% filter(distance > 0)

  cat(sprintf("  [%s | %s] ctrl=%d intr=%d inter=%d\n", name, ct_label, n_distinct(control_df$gene), n_distinct(intronic_df$gene), n_distinct(intergenic_df$gene)))

  if (nrow(intergenic_df) < 2) {
    warning(paste("Skipping", ct_label, "in", name, "- insufficient intergenic genes"))
    return(NULL)
  }

  # Two-sided Mann-Whitney U tests on Fano factor
  wt_ctrl_vs_intr <- if (nrow(intronic_df) >= 2) wilcox.test(control_df$fano, intronic_df$fano) else NULL
  wt_ctrl_vs_inter <- wilcox.test(control_df$fano, intergenic_df$fano)
  wt_intr_vs_inter <- if (nrow(intronic_df) >= 2) wilcox.test(intronic_df$fano, intergenic_df$fano) else NULL

  data.frame(
    tissue = tissue_labels[match(name, tissues)],
    cell_type = ct_label,
    n_cells = n_cells,
    n_control = length(unique(control_df$gene)),
    n_intronic = length(unique(intronic_df$gene)),
    n_intergenic = length(unique(intergenic_df$gene)),
    med_fano_control = round(median(control_df$fano,    na.rm = TRUE), 4),
    med_fano_intronic = round(median(intronic_df$fano,   na.rm = TRUE), 4),
    med_fano_intergenic = round(median(intergenic_df$fano, na.rm = TRUE), 4),
    p_fano_ctrl_vs_intr = if (!is.null(wt_ctrl_vs_intr)) report_p(wt_ctrl_vs_intr$p.value) else NA,
    sig_fano_ctrl_vs_intr = if (!is.null(wt_ctrl_vs_intr)) sig_label(wt_ctrl_vs_intr$p.value) else NA,
    p_fano_ctrl_vs_inter = report_p(wt_ctrl_vs_inter$p.value),
    sig_fano_ctrl_vs_inter = sig_label(wt_ctrl_vs_inter$p.value),
    p_fano_intr_vs_inter = if (!is.null(wt_intr_vs_inter)) report_p(wt_intr_vs_inter$p.value) else NA,
    sig_fano_intr_vs_inter = if (!is.null(wt_intr_vs_inter)) sig_label(wt_intr_vs_inter$p.value) else NA,
    stringsAsFactors = FALSE
  )
}

all_results <- list()
if (!by_cell_type) {
  tissue_labels <- sub("male reproductive glands", "male reproductive gland", tolower(tissue_labels))
  # Use the tissue-wide PAGODA estimates for Table S3.
  for (name in tissues) {
    gene_df <- read.delim(file.path("~/Downloads/PAGODA_correction_remove", paste0(name, ".txt")))
    all_results[[name]] <- run_one_group(gene_df, name, "all cells", NA_integer_, results)
  }
  summary_table <- bind_rows(all_results) %>% select(-cell_type, -n_cells)
  write.csv(summary_table, "~/Downloads/summary_fano_by_tissue_pagoda.csv", row.names = FALSE)
} else {
  library(Matrix)
  library(pagoda2)
  library(hdf5r)
  # Read one tissue at a time to limit memory usage.
  for (aaa in seq_along(filenames)) {
    filename <- filenames[aaa]
    path <- paste0("~/Downloads/SingleCell/", filename)
    lfile <- H5File$new(path, mode = "r")
    name <- str_split_i(str_split_i(filename, "biohub_", 2), "_10x", 1)
    print(paste("Processing:", name))

    cell_names <- lfile[["col_attrs"]][["CellID"]][]
    gene_names <- lfile[["row_attrs"]][["Gene"]][]

    # Cell-type annotation — column varies by tissue
    annot_col <- if (name == "testis") "S_annotation" else "R_annotation"
    cell_types <- lfile[["col_attrs"]][[annot_col]][]
    cat(sprintf("  Using annotation column: %s\n", annot_col))

    aa <- lfile[["matrix"]]
    blocks <- split(seq_along(cell_names), ceiling(seq_along(cell_names) / 1000))
    cc <- do.call(cbind, lapply(blocks, function(i) t(Matrix(aa[i, , drop = FALSE], sparse = TRUE))))
    dimnames(cc) <- list(gene_names, cell_names)
    lfile$close_all()

    # Apply PAGODA to all cells before excluding artefact annotations.
    counts <- gene.vs.molecule.cell.filter(cc, min.cell.size = 500, plot = FALSE)
    rownames(counts) <- make.unique(rownames(counts))
    r <- Pagoda2$new(counts, log.scale = TRUE, n.cores = 1)
    dd <- r$counts
    cell_index <- match(rownames(dd), cell_names)
    stopifnot(!anyNA(cell_index))
    cell_types_2 <- cell_types[cell_index]
    unique_ct <- setdiff(unique(cell_types_2), c(NA_character_, "artefact"))
    rm(cc, counts, r)
    invisible(gc())
    cat(sprintf("  %d cell types found\n", length(unique_ct)))

    for (ct in unique_ct) {
      ct_cells <- which(cell_types_2 == ct)
      if (length(ct_cells) < 3) next   # skip very small populations

      # Subset PAGODA-corrected matrix to this cell type
      dd_ct <- dd[ct_cells, , drop = FALSE]

      mean_ct <- Matrix::colMeans(dd_ct)
      var_ct <- sparseMatrixStats::colVars(dd_ct)
      gene_df <- data.frame(gene = colnames(dd_ct), mean = mean_ct, fano = var_ct / mean_ct)
      result_row <- run_one_group(gene_df, name, ct, nrow(dd_ct), results)
      if (!is.null(result_row)) all_results[[length(all_results) + 1]] <- result_row
    }
    rm(dd)
    invisible(gc())
  }

  summary_table <- bind_rows(all_results)
  write.csv(summary_table, "~/Downloads/summary_fano_by_celltype_pagoda.csv", row.names = FALSE)
}
