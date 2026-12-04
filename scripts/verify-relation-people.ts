import assert from "node:assert/strict";

import { BC_SOURCE_KEY } from "../src/lib/relation/archive-config";
import { ensureBcPerson, listRelationPeople } from "../src/lib/relation/people";
import { localOwnerEmail } from "../src/lib/local-owner";
import { prisma } from "../src/lib/db";

async function main() {
  const user = await prisma.user.findUniqueOrThrow({ where: { email: localOwnerEmail } });
  const first = await ensureBcPerson(user.id);
  const second = await ensureBcPerson(user.id);
  const people = await listRelationPeople(user.id);

  assert.equal(first.id, second.id);
  assert.equal(first.name, "bc");
  assert.equal(first.archive?.sourceKey, BC_SOURCE_KEY);
  assert.equal(people.filter((person) => person.archive?.sourceKey === BC_SOURCE_KEY).length, 1);

  console.log(`PASS bc=${first.id} people=${people.length}`);
  await prisma.$disconnect();
}

main();
