# Figure S10: Count neighboring genes within 20 kb of each TSS
library(dplyr)
library(stringr)

input_dir <- path.expand("~/Downloads/ms_figure/draft_110626")
output_dir <- path.expand("~/Downloads/ms_figure/github_code")
genes <- read.delim(file.path(input_dir, "giant_gene_tissue_TE_table.tsv"), quote = "")
groups <- genes %>% filter(group %in% c("background", "intergenic")) %>% distinct(gene = tolower(trimws(genes)), group)
stopifnot(!anyDuplicated(groups$gene))

cols <- c("seqid", "source", "type", "start", "end", "score", "strand", "phase", "attributes")
gff <- read.delim("~/Downloads/w1118_annotation.gff", header = FALSE, col.names = cols, comment.char = "#", quote = "", na.strings = ".")
gff <- gff %>% filter(type == "gene") %>%
  mutate(gene = tolower(trimws(str_match(attributes, "(?:^|;)gene=([^;]+)")[,2])), gene_id = str_match(attributes, "(?:^|;)ID=([^;]+)")[,2]) %>%
  distinct(gene_id, .keep_all = TRUE)

# Count all overlapping gene intervals on the same scaffold, excluding the focal gene.
density_df <- gff %>% group_by(seqid) %>%
  mutate(tss = ifelse(strand == "+", start, end), n_nearby = findInterval(tss + 20000, sort(start)) - findInterval(tss - 20001, sort(end)) - 1L) %>%
  ungroup() %>% select(-tss) %>% filter(seqid != "DroRef.scaffold.5_RagTag") %>% inner_join(groups, by = "gene") %>%
  mutate(group = ifelse(group == "background", "Background genes", "Intergenic TE-adjacent genes"))
stopifnot(all(density_df$n_nearby >= 0), !anyDuplicated(density_df$gene_id))
write.csv(density_df, file.path(output_dir, "Figure_S10_gene_density.csv"), row.names = FALSE, na = "")
