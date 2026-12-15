# Figure S5: Fano factor distributions across 13 tissues
library(dplyr)
library(ggplot2)

output_dir <- path.expand("~/Downloads/ms_figure/github_code")
input_dir <- path.expand("~/Downloads/PAGODA_correction_remove")
tissues <- c("antenna", "haltere", "leg", "proboscis_MaxillaryPalps", "wing", "body", "body_wall", "head", "heart", "gut", "ovary", "testis", "male_ReproductiveGlands")
tissue_labels <- tolower(gsub("_", " ", gsub("([a-z])([A-Z])", "\\1 \\2", tissues)))
cols <- c("Background genes" = "#A8A8A8", "Genes with intronic TEs" = "#90EE90", "Genes with intergenic TEs" = "#228B22")
sig_label <- function(p) ifelse(p < 0.001, "***", ifelse(p < 0.01, "**", ifelse(p < 0.05, "*", "ns")))

filter_by_rnaseq_first <- function(data, name) {
  filename <- paste0(name, ".txt")
  filepath <- file.path("~/Downloads/RNA-seq", filename)
  genes <- if (file.exists(filepath)) read.delim(filepath)$current_symbol else read.delim(file.path("~/Downloads/RNA-seq/ML", filename))$x
  data %>% filter(tolower(gene) %in% tolower(genes))
}

results <- read.csv("~/Downloads/gene_TE_20kb_window_one2one.1.csv")
TE.1 <- read.csv("~/Downloads/TE_nearest_gene_exon_CDS_multi.txt", sep = "\t", header = FALSE)
TE_keys <- c("seqid", "te_start", "te_end", "te_family", "te_score", "te_strand")
colnames(TE.1) <- c(TE_keys, "annotation_gene", "annotation_distance", "boolean_all", "CDS_overlap", "multi")
# Keep the original gene-distance pairs and use boolean_all for intronic classification.
results <- merge(results, TE.1[, c(TE_keys, "boolean_all")], by = TE_keys)

results_keyed <- results %>% mutate(gene_key = tolower(trimws(gene))) %>% select(-gene)
all_plot_df <- tests <- list()

for (name in tissues) {
  data.1 <- read.delim(file.path(input_dir, paste0(name, ".txt")))
  data.2 <- filter_by_rnaseq_first(data.1, name) %>% mutate(gene_key = tolower(trimws(gene)), mean = as.numeric(mean), fano = as.numeric(fano)) %>% filter(is.finite(mean), mean > 0, is.finite(fano), fano > 0)
  TE.3 <- merge(results_keyed, data.2, by = "gene_key") %>% filter(seqid != "DroRef.scaffold.5_RagTag", gene != "NA", !is.na(distance))
  control_df <- data.2 %>% mutate(group = "Background genes")
  intronic_df <- TE.3 %>% filter(distance == 0, boolean_all == TRUE) %>% mutate(group = "Genes with intronic TEs")
  intergenic_df <- TE.3 %>% filter(distance > 0) %>% mutate(group = "Genes with intergenic TEs")
  all_plot_df[[name]] <- bind_rows(control_df, intronic_df, intergenic_df) %>% select(fano, group)
  wt_fano_ctrl_vs_intr  <- wilcox.test(control_df$fano,   intronic_df$fano)
  wt_fano_ctrl_vs_inter <- wilcox.test(control_df$fano,   intergenic_df$fano)
  wt_fano_intr_vs_inter <- wilcox.test(intronic_df$fano,  intergenic_df$fano)
  tests[[name]] <- data.frame(comparison = c("Intergenic vs. background", "Intronic vs. background", "Intronic vs. intergenic"), p = c(wt_fano_ctrl_vs_inter$p.value, wt_fano_ctrl_vs_intr$p.value, wt_fano_intr_vs_inter$p.value), v = c(2.5, 4.9, 7.3))
}

plot_df_fano <- bind_rows(all_plot_df, .id = "tissue") %>% mutate(tissue = factor(tissue, tissues, tissue_labels), group = factor(group, names(cols)))
medians <- plot_df_fano %>% group_by(tissue, group) %>% summarise(med = log(median(fano)), .groups = "drop")
stats_df <- bind_rows(tests, .id = "tissue") %>% mutate(tissue = factor(tissue, tissues, tissue_labels), sig = sig_label(p), label_x = ifelse(tissue %in% tissue_labels[9:13], -0.55, -2.45))

p_fano <- ggplot(plot_df_fano, aes(x = log(fano), fill = group, colour = group)) +
  geom_density(alpha = 0.35, linewidth = 0.8) +
  geom_vline(data = medians, aes(xintercept = med, colour = group), linetype = "dashed", linewidth = 0.8, show.legend = FALSE) +
  geom_text(data = stats_df, aes(x = label_x, y = Inf, label = comparison, vjust = v), inherit.aes = FALSE, hjust = 0, size = 3.65) +
  geom_text(data = stats_df, aes(x = label_x + 1.59, y = Inf, label = sig, vjust = v), inherit.aes = FALSE, fontface = "bold", size = 3.9) +
  facet_wrap(~tissue, ncol = 4, scales = "free_y", axes = "all") +
  scale_fill_manual(values = cols) + scale_colour_manual(values = cols) +
  scale_x_continuous(breaks = -2:1) +
  theme_bw() + labs(x = "Fano factor (log)", y = "Density") +
  theme(panel.border = element_blank(), panel.grid = element_blank(), axis.line = element_line(colour = "black"),
        axis.text = element_text(size = 11), axis.title = element_text(size = 18), axis.title.y = element_text(margin = margin(r = 24)), panel.spacing = grid::unit(28, "pt"),
        strip.background = element_blank(), strip.text = element_text(size = 14, face = "bold"),
        legend.position = "top", legend.text = element_text(size = 18), legend.title = element_blank(),
        legend.background = element_rect(colour = "grey40"), legend.box.spacing = grid::unit(48, "pt"))

ggsave(file.path(output_dir, "Figure_S5.png"), p_fano, width = 5345, height = 4373, units = "px", dpi = 250, bg = "white")
