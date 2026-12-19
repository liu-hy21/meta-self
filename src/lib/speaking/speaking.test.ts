import {test} from "node:test";
import assert from "node:assert/strict";
import {randomUUID} from "node:crypto";
import {prisma} from "@/lib/db";
import {handleMcpRequest} from "@/lib/mcp/protocol";
import {acceptOfflineOperation} from "@/lib/mobile-offline-sync";
import {reviews} from "./training";
import {speakingTools} from "./contracts";

test("reviews need delayed, independent transfer in the same mode",()=>{
 const event={date:"2026-01-01",level:0,mode:"voice",scene:"L3",skill:"state_conditions" as const,id:"1",feedback:"",phrase:"",coverage:"full",turn:2,reason:"",quote:""};
 const passed={...event,level:2,scene:"L5",date:"2026-01-03"};
 assert.equal(reviews([event,{...passed,date:event.date}])[0].stage,0);
 assert.equal(reviews([event,{...passed,mode:"text"}])[0].stage,0);
 assert.equal(reviews([event,passed])[0].due,"2026-01-10");
 assert.equal(reviews([event,passed,{...passed,date:"2026-01-10",scene:"L6"}])[0].due,"2026-01-31");
});

test("MCP materials, isolated sessions, retries, grading and correction", {skip:process.env.METASELF_RUN_DB_TESTS!=="1"},async()=>{
 const user=await prisma.user.create({data:{email:randomUUID()+"@example.test",passwordHash:"unused"}});
 const call=async(name:string,args:object,userId=user.id)=>{
 const rpc=await handleMcpRequest({jsonrpc:"2.0",id:1,method:"tools/call",params:{name,arguments:args}},userId);
 const result=rpc?.result as {isError?:boolean,content:{text:string}[]};
 if(result.isError)throw Error(result.content[0].text);
 return JSON.parse(result.content[0].text);
 };
 try{
 assert.equal(speakingTools.length,8);
 const id=randomUUID();
 const op={id:randomUUID(),method:"POST",path:"/work/speaking",body:JSON.stringify({id,level:"L1",text:"I build tools."}),createdAt:new Date().toISOString()};
 await acceptOfflineOperation(user.id,op);
 await acceptOfflineOperation(user.id,op);
 await call("add_speaking_material",{level:"L1",text:"I build data services.",replaces:id,operation_id:randomUUID()});
 const list=await call("get_speaking_materials",{});
 assert.equal(list.total,1);
 assert.equal(list.levels.filter((l:{due:boolean})=>l.due).length,5);
 const start={level:"L3",mode:"voice",operation_id:randomUUID()};
 const first=await call("start_speaking_session",start);
 assert.equal(first.scenario.materials[0].text,"I build data services.");
 assert.deepEqual(await call("start_speaking_session",start),first);
 await assert.rejects(call("start_speaking_session",{...start,mode:"text"}));
 const session_id=first.session_id;
 assert.equal((await call("get_speaking_session",{session_id},randomUUID())).session,null);
 const save={session_id,operation_id:randomUUID(),expected_revision:0,turns:[{seq:1,speaker:"partner",text:"Ready?",hint:"none"},{seq:2,speaker:"learner",text:"Yes.",hint:"none"}]};
 const [r1,r2]=await Promise.all([call("save_speaking_turns",save),call("save_speaking_turns",save)]);
 assert.deepEqual(r1,r2);
 assert.equal(r1.next_seq,3);
 await assert.rejects(call("save_speaking_turns",{...save,operation_id:randomUUID()}));
 const assessment={rubric_version:"v1",strength:"concise",feedback:"state conditions",better_phrase:"After approval.",evidence:[{skill:"state_conditions",turn:2,quote:"not spoken",level:0,reason:"No condition"}]};
 const finished=await call("finish_speaking_session",{session_id,expected_revision:1,operation_id:randomUUID(),coverage:"full",assessment});
 assert.equal(finished.status,"pending");
 assessment.evidence[0].quote="Yes.";
 const graded=await call("submit_speaking_assessment",{session_id,expected_revision:2,operation_id:randomUUID(),assessment});
 assert.equal(graded.review.length,1);
 const report=await call("get_speaking_report",{period:"week"});
 assert.equal(report.current.groups["voice:state_conditions"].attempts,1);
 assert.equal(report.audio_fluency,null);
 const read=await call("get_speaking_session",{session_id,after_seq:0});
 assert.equal(read.turns.length,2);
 await prisma.speakingSession.update({where:{id:session_id},data:{endedAt:new Date(Date.now()-3*86400000)}});
 const next=await call("start_speaking_session",{mode:"voice",operation_id:randomUUID()});
 assert.equal(next.scenario.review.source,session_id);
 assert.notEqual(next.scenario.level,"L3");
 }finally{await prisma.user.delete({where:{id:user.id}})}
});
