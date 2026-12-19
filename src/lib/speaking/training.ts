import type { SpeakingSession, SpeakingAssessment } from "@prisma/client";
import { assessment } from "./contracts";
import { levels } from "./materials";

export const scenes=[
  ["introduce","New teammate","用三句话交代职责、服务对象和贡献","What do you work on?","Who uses what you build?","How would you explain your role to a new hire?"],
  ["explain_value","Overseas customer","用公开事实说明产品价值，避免未核实的承诺","Why would a fleet operator use this service?","What problem does the product solve?","How is this useful to a driver?"],
  ["state_conditions","Business partner","练习设定：申请需审批。澄清范围，区分申请与授权","If I ask the assistant, do I get access immediately?","Can two teams share an account?","Can a supplier get temporary test data today?"],
  ["explain_tradeoff","Data engineer","解释术语、取舍和验证计划，区分事实与假设","Is the vehicle offline or is ingestion delayed?","What would you check before increasing throughput?","Can we reduce latency without increasing cost?"],
  ["report_progress","Project lead","分清进展、阻碍、条件和下一次更新","What is blocking the rollout?","Can you commit to Friday?","What would you cut if we lost two weeks?"],
  ["clarify","Overseas stakeholder","先澄清异议，再约定下一步与负责人","Why can't we get this today?","How would you handle a change in scope?","What happens if we disagree about the requirements?"],
];
export const topics=[/入职|介绍|岗位/,/品牌|产品|车型/,/接入|权限|角色|可信/,/架构|技术|开发|数据/,/迭代|上线|进展|项目/,/会议|例会|沟通|协作/];
export type History=SpeakingSession & {assessments:SpeakingAssessment[]};
export function dateKey(d:Date){return new Date(d.getTime()+8*3600000).toISOString().slice(0,10)}
export function samples(history:History[]){
  return history.flatMap(s=>{
    const a=assessment.safeParse(s.assessments[0]?.feedback);
    if(!a.success||!s.endedAt||s.status!=="assessed")return [];
    const seen=new Set<string>();
    return [...a.data.evidence].sort((x,y)=>x.turn-y.turn).filter(e=>{
      if(seen.has(e.skill))return false;
      seen.add(e.skill);return true;
    }).map(e=>({...e,id:s.id,date:dateKey(s.endedAt!),scene:s.level,mode:s.mode,coverage:s.coverage,phrase:a.data.better_phrase,feedback:a.data.feedback}));
  });
}
export function reviews(rows:ReturnType<typeof samples>){
  const map=new Map<string,{skill:string,stage:number,scene:string,date:string,due:string,source:string,mode:string}>();
  for(const e of rows){
    if(e.mode==="rehearsal")continue;
    const key=e.mode+":"+e.skill;
    const old=map.get(key);
    if(!old && e.level>=2)continue;
    if(old && e.level>=2 && (e.date<old.due || e.scene===old.scene))continue;
    const stage=e.level<2?0:Math.min(2,(old?.stage??0)+1);
    const due=new Date(Date.parse(e.date)+[2,7,21][stage]*86400000).toISOString().slice(0,10);
    map.set(key,{skill:e.skill,stage,scene:e.scene,date:e.date,due,source:e.id,mode:e.mode});
  }
  return [...map.values()].sort((a,b)=>a.due.localeCompare(b.due));
}
export function report(history:History[],period:string,anchor:string,skill?:string,mode?:string){
  const start=new Date(anchor);
  if(period==="week")start.setUTCDate(start.getUTCDate()-(start.getUTCDay()+6)%7);
  if(period==="month")start.setUTCDate(1);
  const prior=new Date(start);
  if(period==="month")prior.setUTCMonth(prior.getUTCMonth()-1);
  else prior.setUTCDate(prior.getUTCDate()-(period==="week"?7:1));
  const filtered=history.filter(s=>!mode||s.mode===mode);
  const evidence=samples(filtered).filter(e=>e.date<=anchor&&(!skill||e.skill===skill));
  function summarize(from:string,to:string){
    const rows=evidence.filter(e=>e.date>=from&&e.date<to);
    const sessions=filtered.filter(s=>s.endedAt&&dateKey(s.endedAt)>=from&&dateKey(s.endedAt)<to);
    const groups:Record<string,{attempts:number,independent:number,rate:number|null}>={};
    for(const e of rows){
      const k=e.mode+":"+e.skill;
      const v=groups[k]??={attempts:0,independent:0,rate:null};
      v.attempts++;
      if(e.level>=2&&e.mode!=="rehearsal")v.independent++;
      if(v.attempts>=5&&e.mode!=="rehearsal")v.rate=v.independent/v.attempts;
    }
    return {from,until_exclusive:to,completed:sessions.length,pending:sessions.filter(s=>s.status==="pending").length,groups,examples:rows.slice(-6)};
  }
  const queue=reviews(evidence);
  return {period,anchor,current:summarize(dateKey(start),dateKey(new Date(Date.parse(anchor)+86400000))),previous:summarize(dateKey(prior),dateKey(start)),reviews:queue,next:queue[0]??null,audio_fluency:null,notes:"按模式/能力分组。上期为完整自然周期，本期截至指定日。样本不足5次不计算比例。复测阶段0/1/2为待复测/独立通过/跨场景保持。"};
}
export function chooseScene(skill:string,avoid:string){
  const i=scenes.findIndex(s=>s[0]===skill);
  const options=i===2?[4,5]:i===4?[2,5]:i===3?[1,5]:[0,1,3,5];
  return levels[options.find(index=>levels[index]!==avoid)??0];
}
