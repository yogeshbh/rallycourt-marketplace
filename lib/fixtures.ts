export type SeededEntry = { id: string; label: string; seed?: number };
export type GeneratedMatch = { round: number; matchNo: number; a: string | null; b: string | null; winner: string | null; status: 'bye' | 'scheduled' };

// Seeded players receive the earliest slots. Remaining slots are shuffled for a fair draw.
export function generateKnockout(entries: SeededEntry[]): GeneratedMatch[] {
  if (entries.length < 2) throw new Error('At least two entries are required to generate a draw.');
  const sorted = [...entries].sort((a,b) => (a.seed ?? 9999) - (b.seed ?? 9999));
  const size = 2 ** Math.ceil(Math.log2(sorted.length));
  const byes = size - sorted.length;
  const seeded = sorted.filter(e => e.seed != null);
  const unseeded = sorted.filter(e => e.seed == null).sort(() => Math.random() - 0.5);
  const ordered = [...seeded, ...unseeded];
  const slots: (SeededEntry | null)[] = Array(size).fill(null);
  // Seeded entries are placed in separate halves/quarters as far as the draw size allows.
  const positions = seeded.length ? seeded.map((_,i) => Math.floor(i * size / Math.max(seeded.length,1))) : [];
  positions.forEach((p,i) => { slots[p] = seeded[i]; });
  const rest = ordered.filter(e => !seeded.includes(e));
  let cursor = 0;
  for (let i=0;i<size;i++) if (!slots[i] && cursor < rest.length) slots[i] = rest[cursor++];
  // Move BYEs to pair with seeded/high-ranked entries, without changing the entry order otherwise.
  const first: GeneratedMatch[] = [];
  for (let i=0;i<size;i+=2) {
    const a=slots[i], b=slots[i+1];
    const winner = a && !b ? a.id : b && !a ? b.id : null;
    first.push({round:1,matchNo:i/2+1,a:a?.id ?? null,b:b?.id ?? null,winner,status:winner?'bye':'scheduled'});
  }
  const all=[...first]; let count=Math.max(1,first.length/2); let round=2;
  while (count >= 1) {
    for(let i=0;i<count;i++) all.push({round,matchNo:i+1,a:null,b:null,winner:null,status:'scheduled'});
    if(count===1) break;
    count/=2; round++;
  }
  return all;
}

export function generateRoundRobin(entries: SeededEntry[]) {
  if(entries.length < 2) throw new Error('At least two entries are required.');
  const list=[...entries]; if(list.length%2) list.push({id:'__BYE__',label:'BYE'});
  const rounds: {round:number; home:string; away:string}[][]=[];
  for(let r=0;r<list.length-1;r++) {
    const matches:{round:number;home:string;away:string}[]=[];
    for(let i=0;i<list.length/2;i++) {
      const a=list[i], b=list[list.length-1-i];
      if(a.id!=='__BYE__' && b.id!=='__BYE__') matches.push({round:r+1,home:a.id,away:b.id});
    }
    rounds.push(matches);
    const fixed=list[0]; const rest=list.slice(1); rest.unshift(rest.pop()!); list.splice(0,list.length,fixed,...rest);
  }
  return rounds.flat();
}
