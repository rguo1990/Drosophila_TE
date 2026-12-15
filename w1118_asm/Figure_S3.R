# Figure S3: Percentage of genes filtered out by tissue and TE proximity
library(dplyr)
library(ggplot2)

output_dir <- path.expand("~/Downloads/ms_figure/github_code")
input_dir <- path.expand("~/Downloads/PAGODA_correction_remove")
tissues <- c("antenna", "haltere", "leg", "proboscis_MaxillaryPalps", "wing", "body", "body_wall", "head", "heart", "gut", "ovary", "testis", "male_ReproductiveGlands")
tissue_labels <- tolower(gsub("_", " ", gsub("([a-z])([A-Z])", "\\1 \\2", tissues)))
sig_label <- function(p) ifelse(p < 0.001, "***", ifelse(p < 0.01, "**", ifelse(p < 0.05, "*", "ns")))
rnaseq_dir <- path.expand("~/Downloads/RNA-seq")
normalize_gene <- function(x) tolower(trimws(as.character(x)))
cols <- c("TE-adjacent genes" = "#1B9E77", "Background genes" = "#A8A8A8")

# Exclude RC-associated genes and define TE proximity within 20 kb, including overlaps.
te <- read.csv("~/Downloads/gene_TE_20kb_window_one2one.1.csv") %>% mutate(gene = normalize_gene(gene))
rc_keys <- te$gene[grepl("^RC/", te$te_family)]
te_near <- te %>% filter(seqid != "DroRef.scaffold.5_RagTag", between(distance, 0, 20000), !gene %in% rc_keys) %>% pull(gene)

all_counts <- list()
for (name in tissues) {
  filename <- paste0(name, ".txt")
  data.1 <- read.delim(file.path(input_dir, filename))
  before <- unique(normalize_gene(data.1$gene))
  before <- before[!is.na(before) & nzchar(before) & !before %in% rc_keys]

  # Use the ML gene list when direct RNA-seq data are unavailable.
  filepath <- file.path(rnaseq_dir, filename)
  retained <- if (file.exists(filepath)) read.delim(filepath)$current_symbol else read.delim(file.path(rnaseq_dir, "ML", filename))$x
  stopifnot(length(retained) > 0)
  after <- before[before %in% normalize_gene(retained)]

  tab <- table(filtered = factor(!before %in% after, levels = c(TRUE, FALSE)), adjacent = factor(before %in% te_near, levels = c(TRUE, FALSE)))
  all_counts[[name]] <- data.frame(tissue = name, group = names(cols), n_filtered = tab[1, ], n_total = colSums(tab), p = fisher.test(tab)$p.value)
}

plot_df <- bind_rows(all_counts) %>% mutate(tissue = factor(tissue, tissues, tissue_labels), group = factor(group, names(cols)), percent = 100 * n_filtered / n_total)
# Use unadjusted two-sided Fisher p-values for the significance labels.
sig_df <- plot_df %>% group_by(tissue) %>% summarise(y = max(percent) + 5, p = first(p), .groups = "drop") %>% mutate(x = as.numeric(tissue), label = sig_label(p))

p <- ggplot(plot_df, aes(x = tissue, y = percent, fill = group)) +
  geom_col(position = position_dodge(width = 0.75), width = 0.68) +
  scale_y_continuous(limits = c(0, 100), breaks = seq(0, 100, 20), expand = expansion(mult = c(0, 0.02))) +
  scale_fill_manual(values = cols) +
  labs(x = "Tissue", y = "Genes filtered out (%)", fill = "Gene group") +
  theme_classic(base_size = 12) + theme(axis.text.x = element_text(angle = 45, hjust = 1), legend.position = "top") +
  geom_segment(data = sig_df, aes(x = x - 0.1875, xend = x + 0.1875, y = y, yend = y), inherit.aes = FALSE, linewidth = 0.4) +
  geom_segment(data = sig_df, aes(x = x - 0.1875, xend = x - 0.1875, y = y, yend = y - 1.3), inherit.aes = FALSE, linewidth = 0.4) +
  geom_segment(data = sig_df, aes(x = x + 0.1875, xend = x + 0.1875, y = y, yend = y - 1.3), inherit.aes = FALSE, linewidth = 0.4) +
  geom_text(data = sig_df, aes(x = x, y = y + 1.2, label = label), inherit.aes = FALSE, size = 3.5, vjust = 0)

ggsave(file.path(output_dir, "Figure_S3.png"), p, width = 11, height = 5, dpi = 300)
