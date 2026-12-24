// Shared metrics for the grouped AppKit forms in the scrolling detail pane.
static const CGFloat settingsWidth=560, margin=22, inset=15;

static NSTextField *formLabel(NSString *title,BOOL heading){
    NSTextField *label=[NSTextField labelWithString:title];
    label.font=[NSFont systemFontOfSize:NSFont.systemFontSize weight:heading?NSFontWeightSemibold:NSFontWeightRegular];
    [label sizeToFit];
    return label;
}
static NSTextField *caption(NSString *text){
    NSTextField *label=[NSTextField wrappingLabelWithString:text];
    label.font=[NSFont systemFontOfSize:12];
    label.textColor=NSColor.secondaryLabelColor;
    return label;
}
static NSBox *formBox(void){
    NSBox *box=[NSBox new];
    box.boxType=NSBoxCustom;
    box.cornerRadius=10;
    box.fillColor=NSColor.quaternarySystemFillColor;
    box.borderColor=NSColor.separatorColor;
    box.borderWidth=.5;
    return box;
}
static void rule(NSView *parent,CGFloat x,CGFloat y,CGFloat width){
    NSBox *line=[NSBox new];
    line.boxType=NSBoxSeparator;
    line.autoresizingMask=NSViewWidthSizable;
    line.frame=NSMakeRect(x,y,width,1);
    [parent addSubview:line];
}
static void placeControl(NSView *parent,NSView *control,CGFloat x,CGFloat center,CGFloat width){
    CGFloat h=control.fittingSize.height;
    control.frame=NSMakeRect(round(x),round(center-h*.5),round(width),h);
    [parent addSubview:control];
}
static CGFloat trailing(NSView *row,NSView *control,CGFloat right,CGFloat width){
    if(!width)width=ceil(control.fittingSize.width);
    control.autoresizingMask=NSViewMinXMargin;
    placeControl(row,control,right-width,NSMidY(row.bounds),width);
    return right-width-10;
}

@interface SettingsForm : Form
@property CGFloat cursor;
@property NSBox *group;
@end
@implementation SettingsForm
- (instancetype)init {
    if((self=[super initWithFrame:NSMakeRect(0,0,settingsWidth,0)]))_cursor=18;
    return self;
}
- (void)section:(NSString *)title {
    if(self.group)self.cursor+=20;
    if(title.length){
        NSTextField *heading=formLabel(title,YES);
        placeControl(self,heading,margin+2,self.cursor+9,settingsWidth-2*margin-4);
        self.cursor+=26;
    }
    self.group=formBox();
    self.group.autoresizingMask=NSViewWidthSizable;
    self.group.frame=NSMakeRect(margin,self.cursor,settingsWidth-2*margin,0);
    [self addSubview:self.group];
}
- (Form *)row:(CGFloat)height {
    NSRect bounds=self.group.frame;
    if(bounds.size.height)rule(self,margin+inset,self.cursor,NSWidth(bounds)-2*inset);
    bounds.size.height+=height;
    self.group.frame=bounds;
    Form *row=[[Form alloc] initWithFrame:NSMakeRect(margin+inset,self.cursor,NSWidth(bounds)-2*inset,height)];
    row.autoresizingMask=NSViewWidthSizable;
    [self addSubview:row];
    self.cursor+=height;
    return row;
}
- (void)setting:(NSString *)title help:(NSString *)help control:(NSControl *)control width:(CGFloat)width {
    Form *row=[self row:help.length?60:42];
    CGFloat right=trailing(row,control,NSWidth(row.bounds),width);
    control.accessibilityLabel=title;
    NSTextField *label=formLabel(title,NO);label.autoresizingMask=NSViewWidthSizable;
    placeControl(row,label,0,NSMidY(row.bounds)-(help.length?9:0),right);
    if(help.length){
        NSTextField *detail=caption(help);
        detail.autoresizingMask=NSViewWidthSizable;
        detail.frame=NSMakeRect(0,NSMidY(row.bounds)+1,right,19);
        [row addSubview:detail];
        control.accessibilityHelp=help;
    }
}
- (NSTextField *)note:(NSString *)text {
    NSTextField *note=caption(text);
    note.autoresizingMask=NSViewWidthSizable;
    CGFloat width=settingsWidth-2*margin-6;
    CGFloat h=ceil([note.cell cellSizeForBounds:NSMakeRect(0,0,width-45,CGFLOAT_MAX)].height);
    note.frame=NSMakeRect(margin+3,self.cursor+7,width,h);
    [self addSubview:note];
    self.cursor+=7+h;
    return note;
}
@end
