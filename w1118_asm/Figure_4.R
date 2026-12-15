# Figure 4. Fano factor by intergenic TE age across 13 tissues.
library(dplyr)
library(ggplot2)

# Table S7, threshold 200 (columns S:AH). Keep the reported medians and significance labels.
# https://docs.google.com/spreadsheets/d/1WINpxpu8u02c24T_y-Kvc51oWEfsqqHE/edit?gid=566604564
s7 <- read.csv(text = "tissue,n_bg,n_other,n_young,med_bg,med_other,med_young,sig_bg_other,sig_bg_young,sig_other_young
antenna,5015.0,686.0,101.0,0.6116,0.6126,0.6317,ns,**,*
body wall,4109.0,613.0,78.0,0.6748,0.6779,0.7086,ns,**,**
body,5564.0,783.0,100.0,0.7093,0.7143,0.7221,*,**,*
gut,3621.0,532.0,67.0,0.4296,0.435,0.4508,**,*,ns
haltere,5229.0,732.0,95.0,0.7046,0.7114,0.7378,**,**,*
head,5017.0,746.0,93.0,0.6838,0.6909,0.6974,**,*,ns
heart,3990.0,544.0,77.0,0.4402,0.442,0.4982,ns,***,***
leg,4308.0,577.0,86.0,0.7172,0.7197,0.7225,ns,ns,ns
male Reproductive Glands,3869.0,559.0,81.0,0.3717,0.3726,0.3805,ns,*,ns
ovary,4143.0,587.0,62.0,0.4032,0.4017,0.3958,ns,ns,ns
proboscis Maxillary Palps,5151.0,784.0,97.0,0.6534,0.6533,0.6577,ns,ns,ns
testis,4300.0,699.0,85.0,0.3203,0.328,0.3373,**,*,ns
wing,4367.0,588.0,82.0,0.5425,0.549,0.5641,**,**,*
")
tissue_order <- c("antenna", "haltere", "leg", "proboscis maxillary palps", "wing", "body", "body wall", "head", "heart", "gut", "ovary", "testis", "male reproductive glands")
tissue_id <- function(x) match(gsub("[ _]", "", tolower(x)), gsub(" ", "", tissue_order))
s7$x <- tissue_id(s7$tissue)
s7 <- arrange(s7, x)

# Use the gene-level measurements for the dots. Unassigned hubs are not young.
genes <- read.delim("~/Downloads/giant_gene_tissue_TE_table_ncomponent.tsv")
df <- genes %>% filter(in_tissue, is.finite(fano), fano > 0) %>%
  mutate(x = tissue_id(tissue), young_te = !is.na(number.of.similar.TEs) & number.of.similar.TEs >= 200,
         group = case_when(!TE_status ~ 1L, TE_distance > 0 & TE_class != "RC" & young_te ~ 3L, TE_distance > 0 & TE_class != "RC" ~ 2L)) %>% filter(!is.na(group))
observed <- df %>% group_by(x, group) %>% summarise(n = n(), med = round(median(fano), 4), .groups = "drop") %>% arrange(group, x)

# Check the plotted groups against all 39 Table S7 counts and medians.
stopifnot(identical(s7$x, 1:13), nrow(observed) == 39, !anyNA(df$x))
if (any(observed$n != unlist(s7[2:4])) || any(observed$med != unlist(s7[5:7]))) stop("Gene counts or medians do not match Table S7 at threshold 200.")

group_labels <- c("Background genes", "Genes with other intergenic TEs", "Genes with young TEs")
cols <- setNames(c("#A8A8A8", "#56B4E9", "#E69F00"), group_labels)
offset <- 0.23
df <- df %>% mutate(pos = x + (group - 2) * offset, group = factor(group, levels = 1:3, labels = group_labels))
median_df <- observed %>% mutate(pos = x + (group - 2) * offset)
sig_brackets <- bind_rows(s7 %>% transmute(a = x - offset, b = x, y = 1.43, label = sig_bg_other),
                          s7 %>% transmute(a = x - offset, b = x + offset, y = 1.83, label = sig_bg_young),
                          s7 %>% transmute(a = x, b = x + offset, y = 2.23, label = sig_other_young))

# Jitter only horizontally so each point retains its measured Fano factor.
p_young <- ggplot() +
  geom_point(data = df, aes(pos, log(fano), colour = group), position = position_jitter(width = 0.029, height = 0, seed = 4), size = 1.05, alpha = 0.50) +
  geom_segment(data = median_df, aes(x = pos - 0.1, xend = pos + 0.1, y = log(med), yend = log(med)), linewidth = 1.22) +
  geom_segment(data = sig_brackets, aes(x = a, xend = b, y = y, yend = y), linewidth = 0.46) +
  geom_segment(data = sig_brackets, aes(x = a, xend = a, y = y, yend = y - 0.15), linewidth = 0.46) +
  geom_segment(data = sig_brackets, aes(x = b, xend = b, y = y, yend = y - 0.15), linewidth = 0.46) +
  geom_text(data = sig_brackets, aes((a + b) / 2, y + 0.10, label = label), size = 4.5) +
  scale_colour_manual(values = cols) +
  scale_x_continuous(breaks = 1:13, labels = tissue_order) + scale_y_continuous(breaks = -2:2) +
  coord_cartesian(xlim = c(0.4, 13.6), ylim = c(-2.69, 2.57), expand = FALSE) +
  guides(colour = guide_legend(nrow = 1, override.aes = list(size = 6.8, alpha = 1))) +
  labs(x = NULL, y = "Fano factor (log)", colour = NULL) + theme_classic(base_size = 18) +
  theme(axis.text = element_text(colour = "black", size = 17), axis.text.x = element_text(angle = 45, hjust = 1),
        axis.title.y = element_text(size = 22), axis.line = element_line(linewidth = 0.46), legend.position = "top",
        legend.background = element_rect(colour = "grey40", fill = "white", linewidth = 0.34), legend.text = element_text(size = 16),
        legend.key.width = grid::unit(1.5, "cm"), legend.box.spacing = grid::unit(1.35, "cm"), plot.margin = margin(4, 12, 10, 8))

ggsave("~/Downloads/Figure_4.png", p_young, width = 18, height = 9, dpi = 346, bg = "white")
ggsave("~/Downloads/Figure_4.pdf", p_young, width = 18, height = 9, bg = "white")
