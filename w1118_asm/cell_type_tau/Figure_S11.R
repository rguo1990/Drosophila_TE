# Figure S11: Cell-type specificity by tissue
library(hdf5r)
library(Matrix)
library(pagoda2)
library(dplyr)
library(ggplot2)

input_dir <- path.expand("~/Downloads/ms_figure/draft_110626")
output_dir <- path.expand("~/Downloads/ms_figure/github_code")
loom_dir <- path.expand("~/Downloads/SingleCell")
pagoda_dir <- path.expand("~/Downloads/PAGODA_correction_remove")
genes <- read.delim(file.path(input_dir, "giant_gene_tissue_TE_table.tsv"), quote = "")
tissues <- c("antenna", "haltere", "leg", "proboscis_maxillarypalps", "wing", "body", "body_wall", "head", "heart", "gut", "ovary", "testis", "male_reproductiveglands")
tissue_labels <- c("antenna", "haltere", "leg", "proboscis maxillary palps", "wing", "body", "body wall", "head", "heart", "gut", "ovary", "testis", "male reproductive glands")
cols <- c("Background genes" = "#D0D0D0", "Intergenic TE-adjacent genes" = "#EFB9DA")

# Resolve ambiguous lowercase gene symbols using the original spelling.
normalize_gene <- function(x) tolower(trimws(x))
match_genes <- function(query, reference) {
  q <- normalize_gene(query)
  r <- normalize_gene(reference)
  ix <- match(q, r)
  ambiguous <- q %in% r[duplicated(r)] | q %in% q[duplicated(q)]
  ix[ambiguous] <- match(query[ambiguous], reference)
  stopifnot(!anyDuplicated(ix[!is.na(ix)]))
  ix
}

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

# Assign each eligible gene to its group across the 13 tissues.
genes <- genes %>% mutate(tissue = normalize_gene(tissue)) %>% filter(tissue %in% tissues, group %in% c("background", "intergenic"))
groups <- genes %>% distinct(gene = genes, group) %>% mutate(gene_key = normalize_gene(gene), group = ifelse(group == "background", names(cols)[1], names(cols)[2]))
stopifnot(!anyDuplicated(groups$gene))
ix <- match_genes(groups$gene, expr$gene)
stopifnot(!anyNA(ix), all(is.finite(expr$tau[ix])))
groups <- data.frame(groups[c("gene", "gene_key")], expr[ix, c("n_celltypes", "max_mean", "tau")], group = groups$group)
write.csv(groups, file.path(output_dir, "Figure_S11_groups.csv"), row.names = FALSE)

# Recalculate Tau within each tissue for the violin plots.
m <- mat[ix, , drop = FALSE]
all_plot_df <- list()

for (name in tissues) {
  a <- m[, startsWith(colnames(m), paste0(name, "__")), drop = FALSE]
  stopifnot(ncol(a) > 1)
  data.1 <- data.frame(gene = groups$gene, group = groups$group, tau = calc_tau(a)) %>% filter(is.finite(tau))
  data.2 <- genes %>% filter(tissue == name)
  ix <- match_genes(data.2$genes, data.1$gene)
  keep <- !is.na(ix)
  stopifnot(all(data.1$group[ix[keep]] == ifelse(data.2$group[keep] == "background", names(cols)[1], names(cols)[2])))
  all_plot_df[[name]] <- data.1[ix[keep], ]
}

plot_df <- bind_rows(all_plot_df, .id = "tissue") %>% mutate(tissue = factor(tissue, tissues, tissue_labels), group = factor(group, names(cols)))
counts <- plot_df %>% count(tissue, group) %>% mutate(label = paste0("n = ", format(n, big.mark = ",", trim = TRUE)))
stats_df <- plot_df %>% group_by(tissue) %>% summarise(p = wilcox.test(tau ~ group, exact = FALSE)$p.value, .groups = "drop") %>% mutate(label = sprintf("p = %.2g", p))

p <- ggplot(plot_df, aes(x = group, y = tau, fill = group)) +
  geom_violin(trim = TRUE, scale = "width", width = 0.8, linewidth = 0.32) +
  geom_boxplot(width = 0.15, fill = "white", outlier.shape = NA, linewidth = 0.32) +
  geom_segment(data = stats_df, aes(x = 1, xend = 2, y = 1.04, yend = 1.04, group = tissue), inherit.aes = FALSE, linewidth = 0.35) +
  geom_text(data = stats_df, aes(x = 1.5, y = 1.10, label = label), inherit.aes = FALSE, size = 3.45) +
  geom_text(data = counts, aes(x = group, y = -0.055, label = label), inherit.aes = FALSE, size = 3.1) +
  facet_wrap(~tissue, ncol = 4) +
  scale_y_continuous(breaks = seq(0, 1, 0.25), limits = c(-0.10, 1.14), expand = expansion(0)) +
  scale_fill_manual(values = cols) + labs(x = NULL, y = "Cell-type specificity (Tau)", fill = NULL) +
  theme_classic(base_size = 13) +
  theme(strip.background = element_blank(), strip.text = element_text(face = "bold", size = 12), panel.spacing = grid::unit(1, "lines"),
        axis.line.x = element_blank(), axis.text.x = element_blank(), axis.ticks.x = element_blank(), legend.position = "top", legend.location = "plot",
        axis.title.y = element_text(margin = margin(r = 21)), legend.box.spacing = grid::unit(8, "pt"), plot.margin = margin(3, 7, 11, 6))

ggsave(file.path(output_dir, "Figure_S11.png"), p, width = 5467, height = 3691, units = "px", dpi = 400, bg = "white")
