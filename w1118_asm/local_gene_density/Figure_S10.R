# Figure S10: Number of neighboring genes within 20 kb of the TSS
library(ggplot2)

# Run Calculate_gene_density.R first.
output_dir <- path.expand("~/Downloads/ms_figure/github_code")
genes <- read.csv(file.path(output_dir, "Figure_S10_gene_density.csv"), check.names = FALSE)
cols <- c("Background genes" = "#D3D3D3", "Intergenic TE-adjacent genes" = "#EFB9DA")
genes$group <- factor(genes$group, levels = names(cols))
stopifnot(!anyNA(genes$group), !anyDuplicated(genes$gene_id), all(is.finite(genes$n_nearby)), all(table(genes$group) > 1))
labels <- paste0(names(cols), "\n(n=", format(as.integer(table(genes$group)), big.mark = ",", trim = TRUE), ")")

fig <- ggplot(genes, aes(group, n_nearby)) +
  geom_violin(aes(fill = group), width = 0.9, scale = "width", trim = TRUE, colour = "#333333", linewidth = 0.85) +
  geom_boxplot(width = 0.15, fill = "white", colour = "#333333", linewidth = 0.85, outlier.shape = NA) +
  scale_fill_manual(values = cols) +
  scale_x_discrete(labels = labels, expand = expansion(add = 0.5)) +
  scale_y_continuous(breaks = seq(0, 35, 5)) +
  labs(x = NULL, y = "Number of neighboring genes (TSS ± 20 kb)") +
  theme_classic(base_size = 15) +
  theme(legend.position = "none", axis.line = element_line(linewidth = 0.85), axis.text = element_text(colour = "black", size = 13), plot.margin = margin(14, 16, 8, 8))

ggsave(file.path(output_dir, "Figure_S10.png"), fig, width = 6, height = 6, dpi = 300, bg = "white")
