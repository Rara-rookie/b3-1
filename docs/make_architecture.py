"""b3-1 아키텍처 다이어그램(docs/architecture.png)을 그린다.

    python docs/make_architecture.py

글꼴 의존을 없애려고 라벨은 영어로 쓴다. 한국어 설명은 README 에 있다.
"""
import os

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt                      # noqa: E402
from matplotlib.patches import FancyBboxPatch, FancyArrowPatch   # noqa: E402

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "architecture.png")


def box(ax, x, y, w, h, label, face, edge, size=11, weight="normal", style="round,pad=0.02", va="center"):
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle=style, facecolor=face, edgecolor=edge, linewidth=1.8))
    ty = y + h / 2 if va == "center" else y + h - 0.35
    ax.text(x + w / 2, ty, label, ha="center", va="center", fontsize=size, weight=weight, color="#1f2937")


def arrow(ax, p, q, label, color, dy=0.0, style="-|>"):
    ax.add_patch(FancyArrowPatch(p, q, arrowstyle=style, mutation_scale=16, linewidth=2, color=color))
    ax.text((p[0] + q[0]) / 2 + 0.15, (p[1] + q[1]) / 2 + dy, label, fontsize=9.5, color=color, weight="bold")


fig, ax = plt.subplots(figsize=(12, 8.2), dpi=150)
ax.set_xlim(0, 12)
ax.set_ylim(0, 8.2)
ax.axis("off")

ax.text(6, 7.9, "b3-1  AWS Architecture  (Region: ap-northeast-2 / Seoul)", ha="center", fontsize=15, weight="bold")

# 외부
box(ax, 0.4, 5.9, 2.6, 1.1, "Internet users\nhttp://13.209.14.176/", "#eef2ff", "#4f46e5", size=10)
box(ax, 0.4, 4.2, 2.6, 1.1, "Learner PC\n(SSH :22, my IP/32)", "#fef3c7", "#d97706")
box(ax, 0.4, 1.0, 2.6, 1.5, "IAM user (least privilege)\nEC2/VPC/SG in Seoul\nt2/t3.micro only\nno AdministratorAccess", "#f3f4f6", "#6b7280", size=9)

# 리전 / VPC
ax.add_patch(FancyBboxPatch((3.6, 0.5), 8.1, 7.0, boxstyle="round,pad=0.02", facecolor="#ffffff", edgecolor="#9ca3af", linewidth=1.2, linestyle="--"))
ax.text(3.8, 7.25, "AWS Cloud · ap-northeast-2", fontsize=10, color="#6b7280")
box(ax, 5.4, 6.1, 2.4, 0.9, "Internet Gateway", "#dcfce7", "#16a34a", weight="bold")

ax.add_patch(FancyBboxPatch((4.2, 0.8), 7.2, 4.9, boxstyle="round,pad=0.02", facecolor="#f0f9ff", edgecolor="#0284c7", linewidth=2))
ax.text(4.4, 5.4, "VPC  10.0.0.0/16", fontsize=11, weight="bold", color="#0369a1")

ax.add_patch(FancyBboxPatch((4.6, 1.1), 6.5, 3.8, boxstyle="round,pad=0.02", facecolor="#ecfeff", edgecolor="#0891b2", linewidth=1.8))
ax.text(7.6, 4.62, "Public Subnet  10.0.1.0/24", fontsize=10, weight="bold", color="#0e7490")
ax.text(7.6, 4.42, "(ap-northeast-2a)", fontsize=9, color="#0e7490")

box(ax, 8.4, 3.2, 2.5, 1.1, "Route Table\n0.0.0.0/0 -> IGW\n10.0.0.0/16 -> local", "#fff7ed", "#ea580c", size=9)

ax.add_patch(FancyBboxPatch((5.0, 1.4), 3.1, 2.6, boxstyle="round,pad=0.02", facecolor="#fef2f2", edgecolor="#dc2626", linewidth=2, linestyle="-."))
ax.text(6.55, 3.75, "Security Group (web-sg)", ha="center", fontsize=9.5, weight="bold", color="#b91c1c")
ax.text(6.55, 3.42, "IN  80/tcp  <- 0.0.0.0/0", ha="center", fontsize=8.5, color="#b91c1c")
ax.text(6.55, 3.17, "IN  22/tcp  <- my IP/32", ha="center", fontsize=8.5, color="#b91c1c")
box(ax, 5.35, 1.6, 2.4, 1.35, "EC2 t3.micro + Nginx\nPublic IP 13.209.14.176\nPrivate IP 10.0.1.66\nGET /  ·  GET /health", "#ffffff", "#374151", size=9)
box(ax, 8.4, 1.5, 2.5, 1.2, "EBS gp3 8GiB\n(delete on termination)", "#f5f3ff", "#7c3aed", size=9)

# 요청(들어옴)과 응답(나감)은 같은 경로이므로 양방향 화살표로 그린다.
arrow(ax, (3.0, 6.45), (5.4, 6.55), "(1) HTTP :80", "#4f46e5", dy=0.12, style="<|-|>")
arrow(ax, (3.0, 4.75), (5.4, 6.2), "", "#d97706", style="<|-|>")
ax.text(3.1, 5.45, "SSH :22", fontsize=9.5, color="#d97706", weight="bold")
arrow(ax, (6.6, 6.1), (6.6, 2.95), "", "#16a34a", style="<|-|>")
ax.text(6.45, 4.18, "(2) public IP <-> 10.0.1.66", fontsize=9, color="#16a34a", weight="bold", ha="right")
arrow(ax, (8.4, 3.75), (7.75, 2.6), "", "#ea580c", style="-")
arrow(ax, (7.75, 2.1), (8.4, 2.1), "", "#7c3aed", style="-")
arrow(ax, (7.3, 2.95), (7.3, 6.1), "", "#0891b2")
ax.text(7.45, 5.05, "(3) outbound (apt, curl)", fontsize=9.5, color="#0891b2", weight="bold")
ax.text(6.0, 0.1, "Flow: Internet -> Internet Gateway -> Route Table (0.0.0.0/0 -> IGW) -> Public Subnet -> Security Group -> EC2",
        ha="center", fontsize=9, color="#374151")

fig.savefig(OUT, bbox_inches="tight", facecolor="white")
print("saved", OUT)
