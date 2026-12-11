import { NextResponse } from "next/server";
import { createSupabaseAdminClient } from "@/lib/supabase/admin";

export async function GET() {
  try {
    const supabase = createSupabaseAdminClient();
    const { data, error } = await supabase
      .from("classes")
      .select("id, name, year, department")
      .order("year", { ascending: true })
      .order("department", { ascending: true });

    if (error) {
      return NextResponse.json(
        { error: "Unable to load classes" },
        { status: 500 }
      );
    }

    return NextResponse.json(
      { classes: data ?? [] },
      { headers: { "Cache-Control": "no-store" } }
    );
  } catch {
    return NextResponse.json(
      { error: "Server configuration error" },
      { status: 500 }
    );
  }
}
