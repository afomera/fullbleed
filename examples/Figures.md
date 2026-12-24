# Figures and equations

$$
\sum_{k=1}^{n}k = \frac{n(n+1)}{2}
$$

$$
A = \begin{pmatrix}1 & 2 \\ 3 & 4\end{pmatrix}
$$

$$
\frac{\sqrt{x_i^{2}+\alpha}}{1+\frac{a}{b}}
$$

```mermaid
flowchart LR
    A(Idea) --> B(Draft)
    B --> C{Ready?}
    C -->|Yes| D(Publish)
    C -->|No| B
```

```mermaid
sequenceDiagram
    participant Writer
    participant Editor
    Writer->>Editor: Send draft
    Editor-->>Writer: Suggest edits
```

```mermaid
C4Context
Person(a, "Sam, editor")
System(b,"Wiki")
Rel(a,b,"Uses")
Boundary(zone,"Office") { SystemDb(db,"DB") }
```

```mermaid
mindmap
  root((Topics))
    A & B
      Leaf
    Two
```

```mermaid
architecture-beta
 group cloud(cloud)[Cloud]
 service web(icon)[Web] in cloud
 service db(database)[DB] in cloud
 web:R --> L:db
```

```mermaid
block-beta
 columns 3
 a b c
 block:grp["My Group"]
 d e
 end
 f
 grp --> f
```

```mermaid
requirementDiagram
 requirement req1 {
 id: 1
 text: Sign in
 }
 element app
 req1 <- satisfies - app
```

```mermaid
pie showData
 title Pets
"Dogs & Cats": 10
Birds: 5
```

```mermaid
packet-beta
0-7: Type
+32: Value
```

```mermaid
quadrantChart
A: [0.5,0.2]
```

```mermaid
xychart-beta
x-axis [Q1, Q2]
y-axis "Profit" -10 --> 20
bar [10,-3]
line [0, 10]
```

```mermaid
radar-beta
axis A, B, C
curve Alpha {1,2,3}
```

```mermaid
sankey-beta
A,B,10
B,C,5
```

```mermaid
treemap-beta
Root
   Cats: 5
   Dogs: 4
```

```mermaid
gantt
  title Release
  dateFormat YYYY-MM-DD
  section Draft
  Write :done, a1, 2024-02-28, 2d
  Review :crit, a2, after a1, 3d
  Launch :milestone, after a2, 0d
  Notes :2024-02-29, 2024-03-02
```

```mermaid
gitGraph
 commit id:"first"
 branch topic
 commit id:"Draft & review"
 checkout main
 merge topic tag:"v1"
```

```mermaid
kanban
  todo[To Do]
    a[Draft & review]
    b[Research]@{ticket: X}
  done[Done]
    c[Start]
```

```mermaid
timeline TD
  title History
  section Year
  2020 : Launch : Publish
    : Celebrate
```

```mermaid
journey
    section Shop
    Enter : 3 : John, Amy
    Leave : 5 : Amy
```

```mermaid
erDiagram
USER ||--o{ NOTE : owns
NOTE {
 int id PK
 string title
}
```

```mermaid
classDiagram
Base <|-- Item
class Base {
 +save()
}
Item : +List<T> notes
Item "1" *-- "*" Note : contains
```

```mermaid
stateDiagram-v2
[*] --> Idle
Idle --> Ready: start
Ready --> Idle: reset
Ready --> [*]
```

```mermaid
zenuml
@Actor User
User->API: Login {
DB.fetch() {
return OK
}
}
```
