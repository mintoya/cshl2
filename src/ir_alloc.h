// Equal type IDs mean interchangeable storage. The caller supplies one entry
// per register. Set dedicated for e.g. volatile storage. On return, emit a
// field for each slot == its own index and use regs[r].slot for every r.
// No instruction, argument vector or type ID is modified.
typedef struct {
  ull type_id;
  uc dedicated;
  Reg slot;
  // Scratch for the inclusive lifetime and the list of slots.
  ull first, last;
  Reg next;
  // Latest possible use of an address carried by this value.
  ull until;
  uc addressed, persistent, writes, pinned, shared, rebuild;
  ull size; // input: byte size, or zero if full copies cannot be identified
} Ir_register;

static inline void Ir_touch(Ir_register *regs, Reg r, ull at, ull loop,
                            ull branch, uc read) {
  if (r == Reg_term) return;
  Ir_register *x = &regs[r];
  if (!read && x->writes < 2) ++x->writes;
  if (x->first == 0) {
    x->first = at;
    // A read before a definition may be live on entry. A conditional
    // definition inside a loop may be skipped on subsequent iterations.
    if (read || (loop && branch)) x->first = 1;
  }
  x->last = at;
}

// Propagate how long a pointer's target must remain available. Copying
// a pointer extends its target's lifetime, not the source pointer's slot.
static inline uc Ir_extend(Ir_register *x, ull end) {
  if (x->until >= end) return 0;
  x->until = end;
  return 1;
}

static inline void Ir_addresses(Ir_register *regs, Reg n, const Ir_node *nodes,
                                ull count) {
  ull escape = count + 1;
  for (Reg r = 0; r < n; ++r)
    regs[r].until = regs[r].pinned || regs[r].addressed
                     ? escape : regs[r].last;
  uc changed = 1;
  while (changed) {
    changed = 0;
    for (ull i = count; i > 0; --i) {
      const Ir_node *p = &nodes[i - 1];
      switch (p->tag) {
      case Ir_ldp_enum: {
        Ir_register *src = &regs[p->Ir_ldp.l];
        ull end = regs[p->Ir_ldp.d].until;
        if (end > src->last) src->last = end;
        break;
      }
      case Ir_cast_enum:
        changed |= Ir_extend(&regs[p->Ir_cast.l], regs[p->Ir_cast.d].until);
        break;
      case Ir_math_enum:
        changed |= Ir_extend(&regs[p->Ir_math.l], regs[p->Ir_math.d].until);
        changed |= Ir_extend(&regs[p->Ir_math.r], regs[p->Ir_math.d].until);
        break;
      case Ir_mov_enum:
        if (p->Ir_mov.kind == MOV_VV)
          changed |= Ir_extend(&regs[p->Ir_mov.l], regs[p->Ir_mov.r].until);
        else if (p->Ir_mov.kind == MOV_VP)
          changed |= Ir_extend(&regs[p->Ir_mov.l], escape);
        break;
      case Ir_call_enum:
        for (ull j = 0; p->Ir_call.args[j] != Reg_term; ++j)
          changed |= Ir_extend(&regs[p->Ir_call.args[j]], escape);
        break;
      case Ir_suspend_enum:
        if (p->Ir_suspend != Reg_term)
          changed |= Ir_extend(&regs[p->Ir_suspend], escape);
        break;
      case Ir_ret_enum:
        if (p->Ir_ret != Reg_term)
          changed |= Ir_extend(&regs[p->Ir_ret], escape);
        break;
      default: break;
      }
    }
  }
}

// Structured IR, with valid register indices. parents has room for count
// entries. Positions are one-based so zero denotes no enclosing block.
static inline void Ir_allocate(Ir_register *regs, Reg n, const Ir_node *nodes,
                               ull count, ull *parents) {
  for (Reg r = 0; r < n; ++r) {
    regs[r].first = 0;
    regs[r].last = 0;
    regs[r].slot = r;
    regs[r].addressed = 0;
    regs[r].persistent = 0;
    regs[r].writes = 0;
    regs[r].pinned = 0;
    regs[r].shared = 0;
    regs[r].rebuild = 0;
  }
  ull loop = 0, branch = 0;
  for (ull i = 0; i < count; ++i) {
    const Ir_node *p = &nodes[i];
    ull at = i + 1;
#define READ(r) Ir_touch(regs, (r), at, loop, branch, 1)
#define WRITE(r) Ir_touch(regs, (r), at, loop, branch, 0)
    switch (p->tag) {
    case Ir_pin_enum: regs[p->Ir_pin].pinned = 1; break;
    case Ir_ldp_enum:
      READ(p->Ir_ldp.l);
      regs[p->Ir_ldp.l].addressed = 1;
      WRITE(p->Ir_ldp.d);
      break;
    case Ir_mov_enum:
      READ(p->Ir_mov.l);
      if (p->Ir_mov.kind == MOV_VP || p->Ir_mov.kind == MOV_PP)
        READ(p->Ir_mov.r);
      else
        WRITE(p->Ir_mov.r);
      break;
    case Ir_rom_enum: WRITE(p->Ir_rom.d); break;
    case Ir_math_enum:
      READ(p->Ir_math.l);
      READ(p->Ir_math.r);
      WRITE(p->Ir_math.d);
      break;
    case Ir_cast_enum: READ(p->Ir_cast.l); WRITE(p->Ir_cast.d); break;
    case Ir_fn_enum: WRITE(p->Ir_fn.d); break;
    case Ir_call_enum:
      READ(p->Ir_call.fn);
      for (ull j = 0; p->Ir_call.args[j] != Reg_term; ++j)
        READ(p->Ir_call.args[j]);
      WRITE(p->Ir_call.d);
      break;
    case Ir_arg_enum:
      // All arguments exist together at entry, including unused ones.
      WRITE(p->Ir_arg.d);
      regs[p->Ir_arg.d].first = 1;
      break;
    case Ir_ret_enum: READ(p->Ir_ret); break;
    case Ir_c_enum: WRITE(p->Ir_c.d); break;
    case Ir_if_enum:
      READ(p->Ir_if);
      parents[i] = branch;
      branch = at;
      break;
    case Ir_endif_enum: branch = parents[branch - 1]; break;
    case Ir_loop_enum:
      parents[i] = loop;
      loop = at;
      break;
    case Ir_endloop_enum:
      // Values entering this loop must survive until its last back edge,
      // including repeats targeting it from nested loops.
      for (Reg r = 0; r < n; ++r)
        if (regs[r].first < loop && regs[r].last >= loop)
          regs[r].last = at;
      loop = parents[loop - 1];
      break;
    case Ir_suspend_enum: READ(p->Ir_suspend); break;
    case Ir_else_enum: case Ir_repeat_enum: break;
    }
#undef READ
#undef WRITE
  }

  Ir_addresses(regs, n, nodes, count);
  // The lowering order is usually definition order. Keep the entire span
  // occupied when a later register is assigned to an earlier slot.
  Reg head = Reg_term;
  for (Reg r = 0; r < n; ++r) {
    Ir_register *x = &regs[r];
    if (x->dedicated || x->pinned || !x->first) {
      x->persistent = x->pinned;
      x->slot = r;
      continue;
    }
    // At a full copy the source can hand its slot directly to the
    // destination if this instruction is its last use.
    const Ir_node *first = &nodes[x->first - 1];
    Reg copy = Reg_term;
    if (first->tag == Ir_mov_enum && first->Ir_mov.kind == MOV_VV &&
        first->Ir_mov.r == r && x->size && first->Ir_mov.size == x->size)
      copy = regs[first->Ir_mov.l].slot;
    Reg s = head;
    while (s != Reg_term) {
      Ir_register *y = &regs[s];
      if (y->type_id == x->type_id &&
          (y->last < x->first || (s == copy && y->last == x->first))) {
        x->slot = s;
        y->last = x->last;
        y->shared = 1;
        break;
      }
      s = y->next;
    }
    if (s == Reg_term) {
      x->next = head;
      head = r;
    }
  }
}

// Scratch per instruction. A target is a zero-based successor.
typedef struct { ull target, live; } Ir_flow;

// Select frame slots after allocation. Work in groups of 64 registers so
// scratch space stays linear in the instruction count even for large bodies.
static inline ull Ir_bit(Reg r, ull base) {
  if (r == Reg_term || r < base || r - base >= 64) return 0;
  return 1ULL << (r - base);
}

static inline void Ir_frame(Ir_register *regs, Reg n, const Ir_node *nodes,
                            ull count, Ir_flow *flow) {
  ull branch = 0, loop = 0;
  uc marked = 0;
  for (ull i = 0; i < count; ++i) {
    const Ir_node *p = &nodes[i];
    switch (p->tag) {
    case Ir_if_enum: flow[i].target = branch; branch = i; break;
    case Ir_else_enum: {
      ull parent = flow[branch].target;
      flow[branch].target = i + 1;
      flow[i].target = parent;
      branch = i;
      break;
    }
    case Ir_endif_enum: {
      ull parent = flow[branch].target;
      flow[branch].target = i;
      branch = parent;
      break;
    }
    case Ir_loop_enum: flow[i].target = loop; loop = i; break;
    case Ir_endloop_enum: loop = flow[loop].target; break;
    case Ir_repeat_enum: {
      ull dest = loop;
      for (ui up = p->Ir_repeat; up; --up) dest = flow[dest].target;
      flow[i].target = dest;
      break;
    }
    case Ir_suspend_enum: marked = 1; break;
    default: break;
    }
  }
  // Arguments are captured once, before the first resume.
  for (ull i = 0; i < count; ++i)
    if (nodes[i].tag == Ir_arg_enum) regs[nodes[i].Ir_arg.d].persistent = 1;
  if (!marked) return;
  for (ull base = 0; base < n; base += 64) {
    for (ull i = 0; i < count; ++i) flow[i].live = 0;
    uc changed = 1;
    while (changed) {
      changed = 0;
      ull live = 0;
      for (ull k = count; k; --k) {
        ull i = k - 1;
        const Ir_node *p = &nodes[i];
#define USE(r) (live |= Ir_bit((r), base))
#define DEF(r) (live &= ~Ir_bit((r), base))
        switch (p->tag) {
        case Ir_if_enum: live |= flow[flow[i].target].live; USE(p->Ir_if); break;
        case Ir_else_enum: case Ir_repeat_enum: live = flow[flow[i].target].live; break;
        case Ir_suspend_enum: USE(p->Ir_suspend); break;
        case Ir_ret_enum: live = Ir_bit(p->Ir_ret, base); break;
        case Ir_mov_enum:
          if (p->Ir_mov.kind == MOV_VP || p->Ir_mov.kind == MOV_PP)
            USE(p->Ir_mov.r);
          else if (regs[p->Ir_mov.r].size && p->Ir_mov.size >= regs[p->Ir_mov.r].size)
            DEF(p->Ir_mov.r);
          USE(p->Ir_mov.l);
          break;
        case Ir_rom_enum: DEF(p->Ir_rom.d); break;
        case Ir_math_enum: DEF(p->Ir_math.d); USE(p->Ir_math.l); USE(p->Ir_math.r); break;
        case Ir_cast_enum: DEF(p->Ir_cast.d); USE(p->Ir_cast.l); break;
        case Ir_fn_enum: DEF(p->Ir_fn.d); break;
        case Ir_call_enum:
          DEF(p->Ir_call.d);
          USE(p->Ir_call.fn);
          for (ull j = 0; p->Ir_call.args[j] != Reg_term; ++j) USE(p->Ir_call.args[j]);
          break;
        case Ir_arg_enum: DEF(p->Ir_arg.d); break;
        case Ir_c_enum: DEF(p->Ir_c.d); break;
        case Ir_ldp_enum: DEF(p->Ir_ldp.d); USE(p->Ir_ldp.l); break;
        default: break;
        }
#undef USE
#undef DEF
        if (live != flow[i].live) {
          flow[i].live = live;
          changed = 1;
        }
      }
    }
    for (ull i = 0; i < count; ++i) {
      if (nodes[i].tag != Ir_suspend_enum) continue;
      // The returned operand is consumed before suspension.
      ull after = i + 1 < count ? flow[i + 1].live : 0;
      for (ull r = base; r < n && r < base + 64; ++r) {
        Ir_register *x = &regs[r];
        if ((after & Ir_bit((Reg)r, base)) ||
            (x->addressed && x->first <= i + 1 && x->last > i + 1))
          x->persistent = 1;
      }
    }
  }
  // A unique definition d = &l can be repeated on entry. Preserve l,
  // not a pointer to a field of a particular frame instance.
  for (ull i = 0; i < count; ++i) {
    if (nodes[i].tag != Ir_ldp_enum) continue;
    Reg d = nodes[i].Ir_ldp.d;
    Ir_register *x = &regs[d];
    if (x->persistent && !x->pinned && !x->dedicated && !x->addressed &&
        x->writes == 1 && x->slot == d && !x->shared) {
      regs[nodes[i].Ir_ldp.l].persistent = 1;
      x->persistent = 0;
      x->rebuild = 1;
    }
  }
  // Persist a slot if any occupant survives suspension.
  for (Reg r = 0; r < n; ++r)
    if (regs[r].persistent) regs[regs[r].slot].persistent = 1;
}
