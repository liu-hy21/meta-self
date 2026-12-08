import assert from "node:assert/strict";
import { test } from "node:test";
import { playOutingInput, playRestaurantInput } from "./play-restaurants";

test("restaurant records require a name and clear optional fields on edit", () => {
  assert.deepEqual(playRestaurantInput.parse({
    name: "  山间小馆 ", dishes: " 烤鸡、菌菇饭 ", location: " ", note: " 晚餐建议订位 ",
  }), { name: "山间小馆", dishes: "烤鸡、菌菇饭", location: null, note: "晚餐建议订位" });
  assert.deepEqual(playRestaurantInput.parse({ name: "山间小馆" }), {
    name: "山间小馆", dishes: null, location: null, note: null,
  });
  assert.equal(playRestaurantInput.safeParse({ name: " \n " }).success, false);
  assert.equal(playRestaurantInput.safeParse({ name: "山间小馆", userId: "other" }).success, false);
  assert.equal(playRestaurantInput.safeParse({ name: "长".repeat(121) }).success, false);
});

test("outing records accept activities and keep restaurant fields separate", () => {
  assert.deepEqual(playOutingInput.parse({
    name: " 河畔公园 ", activity: " 日落骑行 ", location: " ", note: " 南门可借车 ",
  }), { name: "河畔公园", activity: "日落骑行", location: null, note: "南门可借车" });
  assert.equal(playOutingInput.safeParse({ name: "河畔公园", dishes: "炒饭" }).success, false);
  assert.equal(playRestaurantInput.safeParse({ name: "小馆", activity: "骑行" }).success, false);
});

test("outing ranges accept both classifications and leave legacy requests unchanged", () => {
  for (const travelRange of ["NEARBY", "AWAY"] as const) {
    assert.equal(playOutingInput.parse({ name: "公园", travelRange }).travelRange, travelRange);
  }
  assert.equal(Object.hasOwn(playOutingInput.parse({ name: "公园" }), "travelRange"), false);
  assert.equal(playOutingInput.safeParse({ name: "公园", travelRange: "UNKNOWN" }).success, false);
  assert.equal(playRestaurantInput.safeParse({ name: "小馆", travelRange: "NEARBY" }).success, false);
});
