#!/usr/bin/env python3
"""Writes small synthetic example files (one per format) into this folder.

All data is random and made up; it exists only to try the previews.
Run: python3 Samples/make_samples.py
"""
import gzip
import os
import random

random.seed(7)
here = os.path.dirname(os.path.abspath(__file__))


def seq(n):
    return "".join(random.choice("ACGT") for _ in range(n))


def path(name):
    return os.path.join(here, name)


with open(path("example.fasta"), "w") as f:
    for i in range(1, 6):
        f.write(f">contig_{i} synthetic example\n")
        s = seq(random.randint(150, 400))
        for j in range(0, len(s), 60):
            f.write(s[j:j + 60] + "\n")

fastq = []
for i in range(1, 2001):
    s = seq(100)
    q = "".join(chr(33 + random.randint(20, 40)) for _ in s)
    fastq.append(f"@read_{i}/1\n{s}\n+\n{q}\n")
with open(path("example.fastq"), "w") as f:
    f.writelines(fastq)
with gzip.open(path("example.fastq.gz"), "wt") as f:
    f.writelines(fastq)
# bgzip-style file: many small gzip members back to back
with open(path("example_multimember.fastq.gz"), "wb") as f:
    for k in range(0, len(fastq), 100):
        f.write(gzip.compress("".join(fastq[k:k + 100]).encode()))

with open(path("example.vcf"), "w") as f:
    f.write("##fileformat=VCFv4.2\n##contig=<ID=chr1,length=1000000>\n##contig=<ID=chr2,length=800000>\n")
    f.write('##INFO=<ID=DP,Number=1,Type=Integer,Description="Depth">\n')
    f.write('##FORMAT=<ID=GT,Number=1,Type=String,Description="Genotype">\n')
    f.write("#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\tFORMAT\tsampleA\tsampleB\n")
    pos = 1000
    for i in range(40):
        pos += random.randint(100, 5000)
        ref = random.choice("ACGT")
        alt = random.choice([b for b in "ACGT" if b != ref])
        if i % 7 == 0:
            alt = ref + seq(3)
        chrom = "chr1" if i < 25 else "chr2"
        flt = "PASS" if i % 5 else "LowQual"
        f.write(f"{chrom}\t{pos}\t.\t{ref}\t{alt}\t{random.randint(20, 99)}\t{flt}\tDP={random.randint(10, 80)}\tGT\t0/1\t1/1\n")

with open(path("example.gtf"), "w") as f:
    start = 11869
    for g in range(1, 6):
        end = start + random.randint(1000, 5000)
        attrs = f'gene_id "GENE{g}"; gene_name "EXAMPLE{g}";'
        f.write(f"chr1\texample\tgene\t{start}\t{end}\t.\t+\t.\t{attrs}\n")
        f.write(f'chr1\texample\ttranscript\t{start}\t{end}\t.\t+\t.\t{attrs} transcript_id "TX{g}";\n')
        s = start
        for e in range(3):
            ee = s + random.randint(100, 300)
            f.write(f'chr1\texample\texon\t{s}\t{ee}\t.\t+\t.\t{attrs} transcript_id "TX{g}"; exon_number "{e + 1}";\n')
            s = ee + random.randint(200, 500)
        start = end + 2000

with open(path("example.bed"), "w") as f:
    f.write("track name=example\n")
    for i in range(30):
        s = random.randint(0, 900000)
        f.write(f"chr{random.choice([1, 2])}\t{s}\t{s + random.randint(50, 2000)}\tpeak_{i + 1}\t{random.randint(0, 1000)}\t{random.choice('+-')}\n")

with open(path("example.sam"), "w") as f:
    f.write("@HD\tVN:1.6\tSO:coordinate\n@SQ\tSN:chr1\tLN:1000000\n@SQ\tSN:chr2\tLN:800000\n")
    f.write("@RG\tID:rg1\tSM:sampleA\n@PG\tID:example\tPN:example-aligner\tVN:1.0\n")
    for i in range(50):
        s = seq(60)
        flag = 4 if i % 10 == 0 else random.choice([0, 16, 99, 147])
        rname = "*" if flag == 4 else "chr1"
        pos = 0 if flag == 4 else 1000 + i * 37
        mapq = 0 if flag == 4 else 60
        cigar = "*" if flag == 4 else "60M"
        f.write(f"read_{i + 1}\t{flag}\t{rname}\t{pos}\t{mapq}\t{cigar}\t*\t0\t0\t{s}\t{'I' * 60}\n")

print("Wrote example files to", here)
